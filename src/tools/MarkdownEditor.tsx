import { useMemo, useState } from "react";
import { marked } from "marked";
import { invoke } from "@tauri-apps/api/core";
import { open } from "@tauri-apps/plugin-dialog";
import { saveBytes } from "../lib/save";

export default function MarkdownEditor() {
  const [text, setText] = useState("# 手边 MD 文档\n\n在左侧写 Markdown，右侧实时预览。\n\n- 支持标题、列表、表格、代码块\n- 可保存为 .md 或导出 .html\n");
  const [title, setTitle] = useState("未命名.md");
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");

  const html = useMemo(() => {
    try {
      return marked.parse(text, { async: false }) as string;
    } catch {
      return "<p>Markdown 解析失败</p>";
    }
  }, [text]);

  const openMd = async () => {
    setError("");
    setMessage("");
    const picked = await open({ multiple: false, filters: [{ name: "Markdown", extensions: ["md", "markdown", "txt"] }] });
    if (typeof picked !== "string") return;
    try {
      const content = await invoke<string>("read_text_file", { path: picked });
      setText(content);
      setTitle(picked.split(/[\\/]/).pop() || "未命名.md");
    } catch (e: any) {
      setError(String(e?.message ?? e));
    }
  };

  const saveMd = async () => {
    setError("");
    setMessage("");
    try {
      const path = await saveBytes(new TextEncoder().encode(text), title.endsWith(".md") ? title : `${title}.md`, [
        { name: "Markdown", extensions: ["md"] },
      ]);
      if (path) {
        setMessage(`已保存 → ${path}`);
        setTitle(path.split(/[\\/]/).pop() || title);
      }
    } catch (e: any) {
      setError(String(e?.message ?? e));
    }
  };

  const exportHtml = async () => {
    setError("");
    setMessage("");
    const doc = `<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><title>${title}</title><style>body{font-family:"Segoe UI","Microsoft YaHei",sans-serif;max-width:820px;margin:40px auto;padding:0 20px;line-height:1.7;color:#1f2430}pre{background:#f4f6fa;padding:12px;border-radius:8px;overflow:auto}code{background:#f1f3f8;padding:2px 5px;border-radius:4px}table{border-collapse:collapse}td,th{border:1px solid #d9dee8;padding:6px 10px}</style></head><body>${html}</body></html>`;
    try {
      const path = await saveBytes(new TextEncoder().encode(doc), `${title.replace(/\.md$/i, "")}.html`, [
        { name: "HTML", extensions: ["html"] },
      ]);
      if (path) setMessage(`已导出 HTML → ${path}`);
    } catch (e: any) {
      setError(String(e?.message ?? e));
    }
  };

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>MD 文档编辑器</h2>
          <p>Markdown 实时预览，保存 .md 或导出 HTML</p>
        </div>
        <div className="row gap">
          <button className="btn" onClick={openMd}>打开…</button>
          <button className="btn" onClick={saveMd}>保存 Markdown…</button>
          <button className="btn primary" onClick={exportHtml}>导出 HTML…</button>
        </div>
      </div>
      <div className="md-wrap">
        <div className="card md-editor">
          <textarea
            className="md-textarea"
            value={text}
            onChange={(e) => setText(e.target.value)}
            spellCheck={false}
          />
        </div>
        <div className="card md-preview-card">
          <div className="md-preview" dangerouslySetInnerHTML={{ __html: html }} />
        </div>
      </div>
      {message && <div className="ok-box">{message}</div>}
      {error && <div className="error-box">{error}</div>}
    </div>
  );
}
