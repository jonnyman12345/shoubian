// OFD -> preview / PDF on-device renderer (pure JS, no JVM).
// Pipeline: OFD zip -> preload embedded fonts (opentype.js) -> EasyOFD renders each
// page to a canvas -> JPEG data URLs for preview / pdf-lib pages for export.

import JSZip from "jszip";
import * as opentype from "opentype.js";
import { PDFDocument } from "pdf-lib";
import * as EasyOFDModule from "easyofd";

type AnyOfd = any;

const FONT_FILE_RE = /\.(ttf|otf)$/i;
const MM_PER_INCH = 25.4;

function resolveCtor(): any {
  const mod: any = EasyOFDModule as any;
  const ctor = mod?.default?.default ?? mod?.default ?? mod ?? (globalThis as any).EasyOFD;
  if (typeof ctor !== "function") {
    const g = (globalThis as any).EasyOFD;
    if (typeof g === "function") return g;
    throw new Error("OFD 渲染组件加载失败");
  }
  return ctor;
}

function sleep(ms: number): Promise<void> {
  return new Promise((r) => setTimeout(r, ms));
}

async function preloadFonts(zip: JSZip): Promise<Map<string, any>> {
  const map = new Map<string, any>();
  for (const name of Object.keys(zip.files)) {
    const entry = zip.files[name];
    if (entry.dir || !FONT_FILE_RE.test(name)) continue;
    try {
      const ab = await entry.async("arraybuffer");
      const font: any = (opentype as any).parse(ab);
      map.set(name.split("/").pop()!, font);
    } catch {
      // A broken font should not abort the whole conversion.
    }
  }
  return map;
}

async function waitFor<T>(check: () => T | null | undefined, timeoutMs: number): Promise<T> {
  const start = Date.now();
  for (;;) {
    let value: T | null | undefined = null;
    try {
      value = check();
    } catch {
      value = null;
    }
    if (value) return value;
    if (Date.now() - start > timeoutMs) throw new Error("解析 OFD 超时，文件可能已损坏");
    await sleep(80);
  }
}

function pagePhysicalBox(pages: any[], index: number): { w: number; h: number } | null {
  const p = pages?.[index];
  const box = p?.area?.physicalBox ?? null;
  const w = Number(box?.w ?? box?.width ?? NaN);
  const h = Number(box?.h ?? box?.height ?? NaN);
  if (!isFinite(w) || !isFinite(h) || w <= 0 || h <= 0) return null;
  return { w, h };
}

function dataUrlBytes(dataUrl: string): Uint8Array {
  const bin = atob(dataUrl.split(",")[1] ?? "");
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

// The renderer draws on a transparent canvas (white comes from CSS); JPEG needs
// an opaque background, so flatten onto white first.
function canvasJpegDataUrl(canvas: HTMLCanvasElement, quality: number): string {
  const tmp = document.createElement("canvas");
  tmp.width = canvas.width;
  tmp.height = canvas.height;
  const ctx = tmp.getContext("2d")!;
  ctx.fillStyle = "#ffffff";
  ctx.fillRect(0, 0, tmp.width, tmp.height);
  ctx.drawImage(canvas, 0, 0);
  return tmp.toDataURL("image/jpeg", quality);
}

type RenderedOfd = {
  canvases: HTMLCanvasElement[];
  pageBoxes: ({ w: number; h: number } | null)[];
};

async function renderOfd(bytes: Uint8Array, dpi: number, onProgress: (message: string) => void): Promise<RenderedOfd> {
  const buf = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;

  onProgress("正在解析 OFD…");
  const zip = await JSZip.loadAsync(buf);
  const fonts = await preloadFonts(zip);
  // EasyOFD looks up glyphs on window.glyFont by font file name; feed it everything
  // we found in the package (some generators put .ttf next to Document.xml, not in Res/).
  (globalThis as any).glyFont = fonts;

  const host = document.createElement("div");
  host.style.cssText = "position:fixed;left:-99999px;top:0;width:900px;overflow:hidden;";
  document.body.appendChild(host);
  try {
    const Ctor = resolveCtor();
    const id = `sb-ofd-${Date.now()}-${Math.floor(Math.random() * 1e5)}`;
    const ofd: AnyOfd = new Ctor(id, host);
    ofd.loadFromBlob(new Blob([buf]));

    await waitFor(() => (ofd.doc && ofd.doc.ofd && ofd.doc.ofd.docBody ? ofd.doc : null), 20000);
    onProgress("正在渲染页面…");

    const docPages = ofd.doc.ofd.docBody[0]?.docRoot?.pages?.page;
    const pages: any[] = Array.isArray(docPages) ? docPages : docPages ? [docPages] : [];

    // Canvas pixels = (96 dpi CSS px) * devicePixelRatio * zoomSize.
    const dpr = window.devicePixelRatio || 1;
    let target = dpi / 96 / dpr;
    const firstBox = pagePhysicalBox(pages, 0);
    if (firstBox) {
      const widthPx = (firstBox.w / MM_PER_INCH) * dpi;
      if (widthPx > 2600) target *= 2600 / widthPx; // guard against huge bitmaps on phones
    }
    ofd.zoomSize = target;
    ofd.viewMode = "continuous";

    let lastErr: any = null;
    for (let attempt = 0; attempt < 3; attempt++) {
      try {
        (globalThis as any).glyFont = fonts;
        ofd.RenderAllPages();
        lastErr = null;
        break;
      } catch (e) {
        lastErr = e;
        await sleep(250);
      }
    }
    if (lastErr) throw new Error(`渲染失败：${lastErr?.message ?? lastErr}`);

    const canvases = Array.from(host.querySelectorAll("canvas")) as HTMLCanvasElement[];
    if (!canvases.length) throw new Error("渲染失败：没有生成页面图像");

    const pageBoxes = canvases.map((_, i) => pagePhysicalBox(pages, i));
    return { canvases, pageBoxes };
  } finally {
    host.remove();
  }
}

export type OfdConvertOptions = {
  /** Output raster resolution (dots per inch). Default 160. */
  dpi?: number;
  onProgress?: (message: string) => void;
};

export type OfdPreviewOptions = {
  /** Preview raster resolution (dots per inch). Default 110. */
  dpi?: number;
  jpegQuality?: number;
  onProgress?: (message: string) => void;
};

/** Render the OFD and return one JPEG data URL per page (white background). */
export async function previewOfd(bytes: Uint8Array, opts: OfdPreviewOptions = {}): Promise<string[]> {
  const dpi = Math.min(Math.max(opts.dpi ?? 110, 72), 200);
  const { canvases } = await renderOfd(bytes, dpi, opts.onProgress ?? (() => {}));
  return canvases.map((c) => canvasJpegDataUrl(c, opts.jpegQuality ?? 0.82));
}

export async function convertOfdToPdf(bytes: Uint8Array, opts: OfdConvertOptions = {}): Promise<Uint8Array> {
  const dpi = Math.min(Math.max(opts.dpi ?? 160, 96), 300);
  const progress = opts.onProgress ?? (() => {});
  const { canvases, pageBoxes } = await renderOfd(bytes, dpi, progress);

  progress(`正在生成 PDF（${canvases.length} 页）…`);
  const pdf = await PDFDocument.create();
  for (let i = 0; i < canvases.length; i++) {
    const canvas = canvases[i];
    const jpeg = dataUrlBytes(canvasJpegDataUrl(canvas, 0.9));
    const img = await pdf.embedJpg(jpeg);
    const box = pageBoxes[i] ?? {
      w: (canvas.width / dpi) * MM_PER_INCH,
      h: (canvas.height / dpi) * MM_PER_INCH,
    };
    const pw = (box.w / MM_PER_INCH) * 72;
    const ph = (box.h / MM_PER_INCH) * 72;
    const page = pdf.addPage([pw, ph]);
    page.drawImage(img, { x: 0, y: 0, width: pw, height: ph });
  }
  return await pdf.save();
}
