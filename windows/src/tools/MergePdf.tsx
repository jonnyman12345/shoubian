import { useState } from "react";
import { PDFDocument } from "pdf-lib";
import { saveBytes } from "../lib/save";

type Item = { id: string; file: File };

export default function MergePdf() {
  const [items, setItems] = useState<Item[]>([]);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");
  const [pageCounts, setPageCounts] = useState<Record<string, number>>({});

  const addFiles = async (list: FileList | null) => {
    if (!list) return;
    const incoming: Item[] = [];
    for (const file of Array.from(list)) {
      incoming.push({ id: `${file.name}-${file.size}-${Math.random().toString(36).slice(2)}`, file });
    }
    const counts: Record<string, number> = { ...pageCounts };
    for (const it of incoming) {
      try {
        const doc = await PDFDocument.load(await it.file.arrayBuffer(), { ignoreEncryption: true });
        counts[it.id] = doc.getPageCount();
      } catch {
        counts[it.id] = -1;
      }
    }
    setPageCounts(counts);
    setItems((prev) => [...prev, ...incoming]);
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

  const merge = async () => {
    if (items.length < 2) return;
    setBusy(true);
    setError("");
    setMessage("");
    try {
      const out = await PDFDocument.create();
      for (const it of items) {
        const src = await PDFDocument.load(await it.file.arrayBuffer());
        const pages = await out.copyPages(src, src.getPageIndices());
        pages.forEach((p) => out.addPage(p));
      }
      const bytes = await out.save();
      const path = await saveBytes(bytes, "合并结果.pdf", [{ name: "PDF 文档", extensions: ["pdf"] }]);
      if (path) setMessage(`已合并 ${out.getPageCount()} 页 → ${path}`);
    } catch (e: any) {
      setError(`合并失败：${e?.message ?? e}`);
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>合并 PDF</h2>
          <p>调整顺序后合并为一个 PDF，全部本机处理</p>
        </div>
      </div>
      <div className="pdf-wrap">
        <div className="card form-card">
          <label className="dropzone">
            <input type="file" accept="application/pdf,.pdf" multiple onChange={(e) => addFiles(e.target.files)} />
            <span>点击选择多个 PDF，或把文件拖到这里</span>
          </label>
          {items.length === 0 ? (
            <p className="muted" style={{ marginTop: 16 }}>还没有添加文件</p>
          ) : (
            <ul className="file-list">
              {items.map((it, idx) => (
                <li key={it.id}>
                  <span className="file-index">{idx + 1}</span>
                  <span className="file-name">{it.file.name}</span>
                  <span className="muted small">
                    {pageCounts[it.id] === -1 ? "无法读取" : `${pageCounts[it.id] ?? "…"} 页`}
                  </span>
                  <button className="icon-btn" onClick={() => move(idx, -1)} disabled={idx === 0}>↑</button>
                  <button className="icon-btn" onClick={() => move(idx, 1)} disabled={idx === items.length - 1}>↓</button>
                  <button
                    className="icon-btn"
                    onClick={() => setItems((prev) => prev.filter((x) => x.id !== it.id))}
                  >
                    ×
                  </button>
                </li>
              ))}
            </ul>
          )}
          <div className="row gap" style={{ marginTop: 18 }}>
            <button className="btn primary" onClick={merge} disabled={busy || items.length < 2}>
              {busy ? "合并中…" : `合并 ${items.length} 个文件`}
            </button>
            <button className="btn ghost" onClick={() => { setItems([]); setPageCounts({}); setMessage(""); }}>
              清空
            </button>
          </div>
          {message && <div className="ok-box">{message}</div>}
          {error && <div className="error-box">{error}</div>}
        </div>
        <div className="card note-card">
          <h3>使用说明</h3>
          <p className="muted">按列表顺序合并；合并前请确认顺序。</p>
          <p className="muted">加密 PDF 可能无法读取，会给出提示。</p>
          <p className="muted">导出的 PDF 保留原页面尺寸与文字。</p>
        </div>
      </div>
    </div>
  );
}
