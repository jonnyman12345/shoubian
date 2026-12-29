import { useMemo, useState } from "react";
import { PDFDocument, degrees } from "pdf-lib";
import { saveBytes } from "../lib/save";

function parsePages(spec: string, total: number): number[] {
  const out = new Set<number>();
  for (const part of spec.split(/[,，\s]+/).filter(Boolean)) {
    const m = part.match(/^(\d+)\s*[-–~]\s*(\d+)$/);
    if (m) {
      const a = Number(m[1]);
      const b = Number(m[2]);
      for (let i = Math.min(a, b); i <= Math.max(a, b); i++) {
        if (i >= 1 && i <= total) out.add(i - 1);
      }
    } else if (/^\d+$/.test(part)) {
      const i = Number(part);
      if (i >= 1 && i <= total) out.add(i - 1);
    }
  }
  return [...out].sort((a, b) => a - b);
}

export default function PdfTools() {
  const [file, setFile] = useState<File | null>(null);
  const [pageCount, setPageCount] = useState(0);
  const [spec, setSpec] = useState("");
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");

  const indices = useMemo(() => parsePages(spec, pageCount), [spec, pageCount]);

  const pick = async (f: File | null) => {
    setFile(null);
    setPageCount(0);
    setMessage("");
    setError("");
    if (!f) return;
    try {
      const doc = await PDFDocument.load(await f.arrayBuffer());
      setFile(f);
      setPageCount(doc.getPageCount());
      setSpec(`1-${doc.getPageCount()}`);
    } catch (e: any) {
      setError(`无法打开 PDF：${e?.message ?? e}`);
    }
  };

  const run = async (op: "extract" | "delete" | "rotate") => {
    if (!file) return;
    if (indices.length === 0) {
      setError("请填写有效的页码，例如 1-3,5");
      return;
    }
    setBusy(true);
    setError("");
    setMessage("");
    try {
      const src = await PDFDocument.load(await file.arrayBuffer());
      let out: PDFDocument;
      let suffix = "";
      if (op === "extract") {
        out = await PDFDocument.create();
        const copied = await out.copyPages(src, indices);
        copied.forEach((p) => out.addPage(p));
        suffix = "提取";
      } else if (op === "delete") {
        out = src;
        [...indices].sort((a, b) => b - a).forEach((i) => out.removePage(i));
        suffix = "删页";
      } else {
        out = src;
        indices.forEach((i) => {
          const page = out.getPage(i);
          page.setRotation(degrees((page.getRotation().angle + 90) % 360));
        });
        suffix = "旋转";
      }
      const bytes = await out.save();
      const base = file.name.replace(/\.pdf$/i, "");
      const path = await saveBytes(bytes, `${base}_${suffix}.pdf`, [{ name: "PDF 文档", extensions: ["pdf"] }]);
      if (path) setMessage(`已导出 ${out.getPageCount()} 页 → ${path}`);
    } catch (e: any) {
      setError(`处理失败：${e?.message ?? e}`);
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>PDF 工具</h2>
          <p>按页码提取、删除或旋转页面</p>
        </div>
      </div>
      <div className="pdf-wrap">
        <div className="card form-card">
          <label className="dropzone">
            <input type="file" accept="application/pdf,.pdf" onChange={(e) => pick(e.target.files?.[0] ?? null)} />
            <span>{file ? file.name : "点击选择一个 PDF 文件"}</span>
          </label>
          {pageCount > 0 && (
            <>
              <div className="kv" style={{ marginTop: 14 }}>
                <span>总页数</span>
                <b>{pageCount} 页</b>
              </div>
              <label style={{ marginTop: 14 }}>页码（1 开始，支持 1-3,5）</label>
              <input className="input" value={spec} onChange={(e) => setSpec(e.target.value)} />
              <div className="muted small" style={{ marginTop: 6 }}>
                已选 {indices.length} 页：{indices.length ? indices.map((i) => i + 1).join(", ") : "—"}
              </div>
              <div className="row gap" style={{ marginTop: 16, flexWrap: "wrap" }}>
                <button className="btn primary" disabled={busy} onClick={() => run("extract")}>提取所选页</button>
                <button className="btn" disabled={busy || indices.length === pageCount} onClick={() => run("delete")}>删除所选页</button>
                <button className="btn" disabled={busy} onClick={() => run("rotate")}>旋转所选页 90°</button>
              </div>
            </>
          )}
          {message && <div className="ok-box">{message}</div>}
          {error && <div className="error-box">{error}</div>}
        </div>
        <div className="card note-card">
          <h3>说明</h3>
          <p className="muted">提取：只保留所选页面，生成新 PDF。</p>
          <p className="muted">删除：删除所选页面（至少要留一页）。</p>
          <p className="muted">旋转：所选页面顺时针旋转 90°。</p>
        </div>
      </div>
    </div>
  );
}
