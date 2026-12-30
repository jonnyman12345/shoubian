import { useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { open, save } from "@tauri-apps/plugin-dialog";
import { isAndroid } from "../lib/platform";
import { saveBytes } from "../lib/save";

export default function Ofd() {
  const [input, setInput] = useState("");
  const [file, setFile] = useState<File | null>(null);
  const [busy, setBusy] = useState(false);
  const [progress, setProgress] = useState("");
  const [output, setOutput] = useState("");
  const [error, setError] = useState("");
  const [pages, setPages] = useState<string[]>([]);
  const [previewBusy, setPreviewBusy] = useState(false);
  const [previewError, setPreviewError] = useState("");

  const startPreview = async (getBytes: () => Promise<Uint8Array>) => {
    setPages([]);
    setPreviewError("");
    setPreviewBusy(true);
    try {
      const bytes = await getBytes();
      const { previewOfd } = await import("../lib/ofd");
      const imgs = await previewOfd(bytes, { dpi: 110 });
      setPages(imgs);
    } catch (e: any) {
      setPreviewError(String(e?.message ?? e));
    } finally {
      setPreviewBusy(false);
    }
  };

  const pick = async () => {
    const p = await open({ multiple: false, filters: [{ name: "OFD", extensions: ["ofd"] }] });
    if (typeof p === "string") {
      setInput(p);
      setOutput("");
      setError("");
      startPreview(async () => {
        const buf = await invoke<ArrayBuffer>("read_file_bytes", { path: p });
        return new Uint8Array(buf);
      });
    }
  };

  const pickAndroid = (f: File | null) => {
    if (!f) return;
    setFile(f);
    setInput(f.name);
    setOutput("");
    setError("");
    startPreview(async () => new Uint8Array(await f.arrayBuffer()));
  };

  const convert = async () => {
    if (!input) return;
    const base = input.split(/[\\/]/).pop()!.replace(/\.ofd$/i, "");

    if (isAndroid) {
      if (!file) return;
      setBusy(true);
      setError("");
      setOutput("");
      setProgress("读取文件…");
      try {
        const bytes = new Uint8Array(await file.arrayBuffer());
        const { convertOfdToPdf } = await import("../lib/ofd");
        const pdf = await convertOfdToPdf(bytes, { dpi: 160, onProgress: setProgress });
        setProgress("保存中…");
        const path = await saveBytes(pdf, `${base}.pdf`, [{ name: "PDF", extensions: ["pdf"] }]);
        if (path) setOutput(path);
        setProgress("");
      } catch (e: any) {
        setError(String(e?.message ?? e));
        setProgress("");
      } finally {
        setBusy(false);
      }
      return;
    }

    const out = await save({ defaultPath: `${base}.pdf`, filters: [{ name: "PDF", extensions: ["pdf"] }] });
    if (typeof out !== "string") return;
    setBusy(true);
    setError("");
    setOutput("");
    try {
      const path = await invoke<string>("ofd_to_pdf", { input, output: out });
      setOutput(path);
    } catch (e: any) {
      setError(String(e?.message ?? e));
    } finally {
      setBusy(false);
    }
  };

  const hasPreview = previewBusy || previewError || pages.length > 0;

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>OFD 转换</h2>
          <p>{isAndroid ? "OFD 转为 PDF（本机转换，无需联网）" : "OFD 转为 PDF（内置 Java 转换组件）"}</p>
        </div>
      </div>
      <div className="pdf-wrap">
        <div className="ofd-main">
          <div className="card form-card">
            <div className="row gap">
              {isAndroid ? (
                <label className="btn" style={{ margin: 0 }}>
                  选择 OFD…
                  <input
                    type="file"
                    accept="*/*"
                    style={{ display: "none" }}
                    onChange={(e) => pickAndroid(e.target.files?.[0] ?? null)}
                  />
                </label>
              ) : (
                <button className="btn" onClick={pick}>选择 OFD…</button>
              )}
              <span className="file-name">{input || "还没有选择文件"}</span>
            </div>
            <button className="btn primary" style={{ marginTop: 16 }} onClick={convert} disabled={busy || !input}>
              {busy ? "转换中…" : "转换并保存 PDF"}
            </button>
            {progress && <div className="muted small" style={{ marginTop: 8 }}>{progress}</div>}
            {output && <div className="ok-box">已生成：{output}</div>}
            {error && <div className="error-box">{error}</div>}
          </div>

          {hasPreview && (
            <div className="card ofd-preview-card">
              <div className="ofd-preview-head">
                <h3>文档预览</h3>
                {pages.length > 0 && <span className="muted small">共 {pages.length} 页</span>}
              </div>
              {previewBusy && <p className="muted">正在渲染预览…</p>}
              {previewError && <div className="error-box">预览失败：{previewError}</div>}
              {pages.length > 0 && (
                <div className="ofd-preview-scroll">
                  {pages.map((src, i) => (
                    <div className="ofd-preview-page" key={i}>
                      <img src={src} alt={`第 ${i + 1} 页`} />
                      <span className="ofd-preview-num">{i + 1} / {pages.length}</span>
                    </div>
                  ))}
                </div>
              )}
            </div>
          )}
        </div>

        <div className="card note-card">
          <h3>说明</h3>
          <p className="muted">
            {isAndroid
              ? "在手机上直接解析 OFD 并生成 PDF，保存到 Download 目录；文字以图像形式呈现，适合查看、转发与打印。"
              : "使用 ofdrw-converter 的 iText 引擎，保留中文文本与版式。"}
          </p>
          <p className="muted">选中文件后先在本页显示各页预览，确认无误再转换并保存 PDF。</p>
        </div>
      </div>
    </div>
  );
}
