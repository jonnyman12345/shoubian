import { useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { open } from "@tauri-apps/plugin-dialog";

type Item = { id: string; file: File; url: string };

async function convertOne(item: Item, maxEdge: number, format: string, quality: number): Promise<{ bytes: Uint8Array; ext: string }> {
  const bitmap = await createImageBitmap(item.file);
  let w = bitmap.width;
  let h = bitmap.height;
  if (maxEdge > 0) {
    const scale = Math.min(1, maxEdge / Math.max(w, h));
    w = Math.max(1, Math.round(w * scale));
    h = Math.max(1, Math.round(h * scale));
  }
  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext("2d")!;
  if (format === "jpeg") {
    ctx.fillStyle = "#fff";
    ctx.fillRect(0, 0, w, h);
  }
  ctx.drawImage(bitmap, 0, 0, w, h);
  bitmap.close?.();
  const mime = format === "jpeg" ? "image/jpeg" : format === "webp" ? "image/webp" : "image/png";
  const blob: Blob = await new Promise((resolve, reject) =>
    canvas.toBlob((b) => (b ? resolve(b) : reject(new Error("浏览器不支持该输出格式"))), mime, quality)
  );
  const ext = format === "jpeg" ? "jpg" : format;
  return { bytes: new Uint8Array(await blob.arrayBuffer()), ext };
}

export default function ImageConvert() {
  const [items, setItems] = useState<Item[]>([]);
  const [maxEdge, setMaxEdge] = useState("1920");
  const [format, setFormat] = useState("jpeg");
  const [quality, setQuality] = useState(82);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");

  const add = (list: FileList | null) => {
    if (!list) return;
    const next: Item[] = [];
    for (const file of Array.from(list)) {
      next.push({ id: `${file.name}-${file.size}-${Math.random().toString(36).slice(2)}`, file, url: URL.createObjectURL(file) });
    }
    setItems((prev) => [...prev, ...next]);
    setMessage("");
    setError("");
  };

  const convert = async () => {
    if (items.length === 0) return;
    const dir = await open({ directory: true, multiple: false, title: "选择输出文件夹" });
    if (typeof dir !== "string") return;
    setBusy(true);
    setError("");
    setMessage("");
    let ok = 0;
    const failed: string[] = [];
    try {
      for (const it of items) {
        try {
          const { bytes, ext } = await convertOne(it, Math.max(0, Number(maxEdge) || 0), format, quality / 100);
          const base = it.file.name.replace(/\.[^.]+$/, "");
          await invoke("write_file", { path: `${dir}/${base}.${ext}`, contents: Array.from(bytes) });
          ok += 1;
        } catch (e: any) {
          failed.push(`${it.file.name}（${e?.message ?? e}）`);
        }
      }
      setMessage(`已转换 ${ok} 张 → ${dir}`);
      if (failed.length) setError(`失败 ${failed.length} 张：${failed.join("；")}`);
    } catch (e: any) {
      setError(String(e?.message ?? e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>图片压缩转换</h2>
          <p>调整尺寸，输出 JPG / PNG / WebP</p>
        </div>
      </div>
      <div className="pdf-wrap">
        <div className="card form-card">
          <label className="dropzone">
            <input type="file" accept="image/*" multiple onChange={(e) => add(e.target.files)} />
            <span>点击选择图片，可多选</span>
          </label>
          {items.length > 0 && (
            <ul className="file-list image-list">
              {items.map((it) => (
                <li key={it.id}>
                  <img src={it.url} alt="" className="thumb" />
                  <span className="file-name">{it.file.name}</span>
                  <span className="muted small">{(it.file.size / 1024).toFixed(0)} KB</span>
                  <button
                    className="icon-btn"
                    onClick={() => {
                      URL.revokeObjectURL(it.url);
                      setItems((prev) => prev.filter((x) => x.id !== it.id));
                    }}
                  >
                    ×
                  </button>
                </li>
              ))}
            </ul>
          )}
          <div className="form-grid" style={{ marginTop: 16 }}>
            <div>
              <label>最长边（0 = 保持原尺寸）</label>
              <input className="input" value={maxEdge} onChange={(e) => setMaxEdge(e.target.value.replace(/[^\d]/g, ""))} />
            </div>
            <div>
              <label>输出格式</label>
              <select className="input" value={format} onChange={(e) => setFormat(e.target.value)}>
                <option value="jpeg">JPG</option>
                <option value="png">PNG</option>
                <option value="webp">WebP</option>
              </select>
            </div>
            <div>
              <label>质量 {quality}%</label>
              <input type="range" min={40} max={100} value={quality} onChange={(e) => setQuality(Number(e.target.value))} style={{ width: "100%" }} />
            </div>
          </div>
          <div className="row gap" style={{ marginTop: 16 }}>
            <button className="btn primary" onClick={convert} disabled={busy || items.length === 0}>
              {busy ? "转换中…" : `转换 ${items.length} 张并选择输出文件夹…`}
            </button>
            <button
              className="btn ghost"
              onClick={() => {
                items.forEach((it) => URL.revokeObjectURL(it.url));
                setItems([]);
                setMessage("");
                setError("");
              }}
            >
              清空
            </button>
          </div>
          {message && <div className="ok-box">{message}</div>}
          {error && <div className="error-box">{error}</div>}
        </div>
        <div className="card note-card">
          <h3>说明</h3>
          <p className="muted">支持 JPG / PNG / WebP 等浏览器可解码格式；HEIC 暂不支持。</p>
          <p className="muted">输出到所选文件夹，同文件名会覆盖。</p>
        </div>
      </div>
    </div>
  );
}
