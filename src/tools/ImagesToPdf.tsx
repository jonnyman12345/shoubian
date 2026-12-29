import { useState } from "react";
import { PDFDocument } from "pdf-lib";
import { saveBytes } from "../lib/save";

type Item = { id: string; file: File; url: string };

const PAGE_W = 595.28;
const PAGE_H = 841.89;
const MARGIN = 36;

export default function ImagesToPdf() {
  const [items, setItems] = useState<Item[]>([]);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");

  const add = (list: FileList | null) => {
    if (!list) return;
    const next: Item[] = [];
    for (const file of Array.from(list)) {
      if (!/image\/(jpeg|png)/.test(file.type) && !/\.(jpe?g|png)$/i.test(file.name)) continue;
      next.push({ id: `${file.name}-${file.size}-${Math.random().toString(36).slice(2)}`, file, url: URL.createObjectURL(file) });
    }
    setItems((prev) => [...prev, ...next]);
    setMessage("");
    setError("");
  };

  const move = (idx: number, dir: -1 | 1) => {
    setItems((prev) => {
      const next = [...prev];
      const j = idx + dir;
      if (j < 0 || j >= next.length) return prev;
      [next[idx], next[j]] = [next[j], next[idx]];
      return next;
    });
  };

  const build = async () => {
    if (items.length === 0) return;
    setBusy(true);
    setError("");
    setMessage("");
    try {
      const pdf = await PDFDocument.create();
      for (const it of items) {
        const bytes = await it.file.arrayBuffer();
        const isPng = /png$/i.test(it.file.type) || /\.png$/i.test(it.file.name);
        const img = isPng ? await pdf.embedPng(bytes) : await pdf.embedJpg(bytes);
        const page = pdf.addPage([PAGE_W, PAGE_H]);
        const maxW = PAGE_W - MARGIN * 2;
        const maxH = PAGE_H - MARGIN * 2;
        const scale = Math.min(maxW / img.width, maxH / img.height);
        const w = img.width * scale;
        const h = img.height * scale;
        page.drawImage(img, { x: (PAGE_W - w) / 2, y: (PAGE_H - h) / 2, width: w, height: h });
      }
      const out = await pdf.save();
      const path = await saveBytes(out, "图片转PDF.pdf", [{ name: "PDF 文档", extensions: ["pdf"] }]);
      if (path) setMessage(`已生成 ${items.length} 页 → ${path}`);
    } catch (e: any) {
      setError(`生成失败：${e?.message ?? e}`);
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>图片转 PDF</h2>
          <p>JPG / PNG 每张一页，A4 居中适配</p>
        </div>
      </div>
      <div className="pdf-wrap">
        <div className="card form-card">
          <label className="dropzone">
            <input type="file" accept="image/jpeg,image/png,.jpg,.jpeg,.png" multiple onChange={(e) => add(e.target.files)} />
            <span>点击选择图片，可多选</span>
          </label>
          {items.length > 0 && (
            <ul className="file-list image-list">
              {items.map((it, idx) => (
                <li key={it.id}>
                  <img src={it.url} alt="" className="thumb" />
                  <span className="file-name">{it.file.name}</span>
                  <button className="icon-btn" onClick={() => move(idx, -1)} disabled={idx === 0}>↑</button>
                  <button className="icon-btn" onClick={() => move(idx, 1)} disabled={idx === items.length - 1}>↓</button>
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
          <div className="row gap" style={{ marginTop: 18 }}>
            <button className="btn primary" onClick={build} disabled={busy || items.length === 0}>
              {busy ? "生成中…" : `生成 PDF（${items.length} 页）`}
            </button>
            <button
              className="btn ghost"
              onClick={() => {
                items.forEach((it) => URL.revokeObjectURL(it.url));
                setItems([]);
                setMessage("");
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
          <p className="muted">支持 JPG 和 PNG；HEIC 暂不支持，请先转成 JPG。</p>
          <p className="muted">页面为 A4 纵向，图片保持比例居中。</p>
        </div>
      </div>
    </div>
  );
}
