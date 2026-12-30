// 健康小助手的附件提取：图片压成 dataURL，PDF 提取文本（扫描件按页转图），
// docx 用 JSZip 读取 word/document.xml，txt 等直接读文本。

export type Attachment = {
  id: string;
  kind: "image" | "text";
  name: string;
  dataUrl?: string;
  text?: string;
};

// Android WebView（Chrome 124 及更早）缺少 pdf.js 6 用到的新 API，补上
if (typeof (Promise as any).try !== "function") {
  (Promise as any).try = function (fn: (...args: any[]) => any, ...args: any[]) {
    return new Promise((resolve) => resolve(fn(...args)));
  };
}
for (const Ctor of [Map, WeakMap] as any[]) {
  if (typeof Ctor.prototype.getOrInsert !== "function") {
    Ctor.prototype.getOrInsert = function (k: any, v: any) {
      if (this.has(k)) return this.get(k);
      this.set(k, v);
      return v;
    };
  }
  if (typeof Ctor.prototype.getOrInsertComputed !== "function") {
    Ctor.prototype.getOrInsertComputed = function (k: any, fn: (key: any) => any) {
      if (this.has(k)) return this.get(k);
      const v = fn(k);
      this.set(k, v);
      return v;
    };
  }
}
if (typeof (Uint8Array.prototype as any).toHex !== "function") {
  (Uint8Array.prototype as any).toHex = function () {
    let s = "";
    for (let i = 0; i < this.length; i++) s += this[i].toString(16).padStart(2, "0");
    return s;
  };
}
if (typeof (Uint8Array.prototype as any).toBase64 !== "function") {
  (Uint8Array.prototype as any).toBase64 = function () {
    let s = "";
    for (let i = 0; i < this.length; i++) s += String.fromCharCode(this[i]);
    return btoa(s);
  };
}

const MAX_IMAGE_EDGE = 1400;
const MAX_TEXT_CHARS = 12000;
const MAX_PDF_IMAGE_PAGES = 4;
const MAX_PDF_TEXT_PAGES = 30;

const TEXT_EXTS = new Set([
  "txt", "md", "markdown", "csv", "tsv", "json", "xml", "log", "ini", "yaml", "yml",
]);

export const MAX_IMAGES = 4;
export const MAX_TEXT_FILES = 3;

function newId(prefix: string): string {
  return `${prefix}-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
}

function extOf(name: string): string {
  const i = name.lastIndexOf(".");
  return i >= 0 ? name.slice(i + 1).toLowerCase() : "";
}

function clipText(text: string): string {
  const trimmed = text.trim();
  if (trimmed.length <= MAX_TEXT_CHARS) return trimmed;
  return `${trimmed.slice(0, MAX_TEXT_CHARS)}\n…（已截断，原文共 ${trimmed.length} 字）`;
}

export async function fileToDataUrl(file: File | Blob, maxEdge = MAX_IMAGE_EDGE): Promise<string> {
  const bitmap = await createImageBitmap(file);
  const scale = Math.min(1, maxEdge / Math.max(bitmap.width, bitmap.height));
  const w = Math.max(1, Math.round(bitmap.width * scale));
  const h = Math.max(1, Math.round(bitmap.height * scale));
  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext("2d")!;
  ctx.fillStyle = "#fff";
  ctx.fillRect(0, 0, w, h);
  ctx.drawImage(bitmap, 0, 0, w, h);
  bitmap.close?.();
  return canvas.toDataURL("image/jpeg", 0.86);
}

async function loadPdfjs() {
  const pdfjs = await import("pdfjs-dist");
  const workerMod = await import("pdfjs-dist/build/pdf.worker.min.mjs?url");
  pdfjs.GlobalWorkerOptions.workerSrc = (workerMod as any).default ?? (workerMod as any);
  return pdfjs;
}

async function pdfAttachments(file: File): Promise<Attachment[]> {
  const pdfjs = await loadPdfjs();
  const data = new Uint8Array(await file.arrayBuffer());
  const loadingTask = pdfjs.getDocument({ data });
  const doc = await loadingTask.promise;
  try {
    // 先尝试可搜索文本（文字型 PDF）
    const chunks: string[] = [];
    const textPages = Math.min(doc.numPages, MAX_PDF_TEXT_PAGES);
    for (let i = 1; i <= textPages; i++) {
      const page = await doc.getPage(i);
      const content = await page.getTextContent();
      const line = content.items
        .map((it: any) => (typeof it.str === "string" ? it.str : ""))
        .join(" ")
        .replace(/\s+/g, " ")
        .trim();
      if (line) chunks.push(line);
    }
    const text = chunks.join("\n").trim();
    if (text.length >= 40) {
      return [
        {
          id: newId("pdf"),
          kind: "text",
          name: file.name,
          text: clipText(`（PDF 共 ${doc.numPages} 页，以下为提取文字）\n${text}`),
        },
      ];
    }

    // 扫描件/图片型 PDF → 每页转成图片（最多 4 页）
    const out: Attachment[] = [];
    const pages = Math.min(doc.numPages, MAX_PDF_IMAGE_PAGES);
    for (let i = 1; i <= pages; i++) {
      const page = await doc.getPage(i);
      const base = page.getViewport({ scale: 1 });
      const scale = Math.min(2.2, 1500 / Math.max(base.width, base.height));
      const viewport = page.getViewport({ scale });
      const canvas = document.createElement("canvas");
      canvas.width = Math.round(viewport.width);
      canvas.height = Math.round(viewport.height);
      const ctx = canvas.getContext("2d")!;
      ctx.fillStyle = "#fff";
      ctx.fillRect(0, 0, canvas.width, canvas.height);
      await page.render({ canvasContext: ctx, viewport, canvas } as any).promise;
      out.push({
        id: newId("pdfimg"),
        kind: "image",
        name: `${file.name} 第 ${i} 页`,
        dataUrl: canvas.toDataURL("image/jpeg", 0.85),
      });
    }
    if (!out.length) throw new Error("PDF 内容为空");
    return out;
  } finally {
    try {
      await loadingTask.destroy();
    } catch {}
  }
}

function decodeXmlEntities(s: string): string {
  return s
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&#(\d+);/g, (_, n) => String.fromCharCode(Number(n)))
    .replace(/&amp;/g, "&");
}

async function docxAttachments(file: File): Promise<Attachment[]> {
  const JSZip = (await import("jszip")).default;
  const zip = await JSZip.loadAsync(await file.arrayBuffer());
  const entry = zip.file("word/document.xml");
  if (!entry) throw new Error("不是有效的 .docx 文件");
  const xml = await entry.async("string");
  const text = xml
    .replace(/<w:tab[^>]*\/>/g, "\t")
    .replace(/<w:br[^>]*\/>/g, "\n")
    .replace(/<\/w:p>/g, "\n")
    .replace(/<[^>]+>/g, "");
  const cleaned = decodeXmlEntities(text)
    .split("\n")
    .map((l) => l.replace(/[ \t]+$/g, ""))
    .filter((l, i, arr) => l.trim() !== "" || (i > 0 && arr[i - 1].trim() !== ""))
    .join("\n")
    .trim();
  if (!cleaned) throw new Error("文档里没有可读取的文字");
  return [{ id: newId("docx"), kind: "text", name: file.name, text: clipText(cleaned) }];
}

export async function extractAttachment(file: File): Promise<Attachment[]> {
  const type = file.type || "";
  const ext = extOf(file.name);

  if (type.startsWith("image/")) {
    return [{ id: newId("img"), kind: "image", name: file.name, dataUrl: await fileToDataUrl(file) }];
  }
  if (type === "application/pdf" || ext === "pdf") {
    return await pdfAttachments(file);
  }
  if (ext === "docx" || type.includes("wordprocessingml")) {
    return await docxAttachments(file);
  }
  if (ext === "doc") {
    throw new Error("旧版 .doc 暂不支持，请另存为 .docx 或 PDF 后上传");
  }
  if (type.startsWith("text/") || TEXT_EXTS.has(ext)) {
    const text = await file.text();
    if (!text.trim()) throw new Error("文件内容为空");
    return [{ id: newId("txt"), kind: "text", name: file.name, text: clipText(text) }];
  }
  throw new Error(`暂不支持该文件类型：${file.name}`);
}

/** 把文本附件拼进发给模型的用户消息里 */
export function buildUserContent(prompt: string, attachments: Attachment[]): string {
  const texts = attachments.filter((a) => a.kind === "text" && a.text);
  if (!texts.length) return prompt;
  const body = texts.map((a) => `【文件：${a.name}】\n${a.text}`).join("\n\n");
  return prompt ? `${prompt}\n\n${body}` : body;
}
