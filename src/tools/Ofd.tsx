import { useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { open, save } from "@tauri-apps/plugin-dialog";

export default function Ofd() {
  const [input, setInput] = useState("");
  const [busy, setBusy] = useState(false);
  const [output, setOutput] = useState("");
  const [error, setError] = useState("");

  const pick = async () => {
    const p = await open({ multiple: false, filters: [{ name: "OFD", extensions: ["ofd"] }] });
    if (typeof p === "string") {
      setInput(p);
      setOutput("");
      setError("");
    }
  };

  const convert = async () => {
    if (!input) return;
    const base = input.split(/[\\/]/).pop()!.replace(/\.ofd$/i, "");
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

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>OFD 转换</h2>
          <p>OFD 转为 PDF（内置 Java 转换组件）</p>
        </div>
      </div>
      <div className="pdf-wrap">
        <div className="card form-card">
          <div className="row gap">
            <button className="btn" onClick={pick}>选择 OFD…</button>
            <span className="file-name">{input || "还没有选择文件"}</span>
          </div>
          <button className="btn primary" style={{ marginTop: 16 }} onClick={convert} disabled={busy || !input}>
            {busy ? "转换中…" : "转换并保存 PDF…"}
          </button>
          {output && <div className="ok-box">已生成：{output}</div>}
          {error && <div className="error-box">{error}</div>}
        </div>
        <div className="card note-card">
          <h3>说明</h3>
          <p className="muted">使用 ofdrw-converter 的 iText 引擎，保留中文文本与版式。</p>
          <p className="muted">当前版本提供 OFD → PDF 转换；OFD 原样预览/打印可先用转换后的 PDF。</p>
        </div>
      </div>
    </div>
  );
}
