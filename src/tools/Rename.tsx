import { useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { open } from "@tauri-apps/plugin-dialog";

type DirItem = { name: string; is_dir: boolean; size: number };

function newName(name: string, find: string, replaceWith: string, prefix: string): string {
  const dot = name.lastIndexOf(".");
  const hasExt = dot > 0;
  const stem = hasExt ? name.slice(0, dot) : name;
  const ext = hasExt ? name.slice(dot) : "";
  let s = stem;
  if (find) s = s.split(find).join(replaceWith);
  return `${prefix}${s}${ext}`;
}

export default function Rename() {
  const [folder, setFolder] = useState("");
  const [items, setItems] = useState<DirItem[]>([]);
  const [find, setFind] = useState("");
  const [replaceWith, setReplaceWith] = useState("");
  const [prefix, setPrefix] = useState("");
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  const choose = async () => {
    setError("");
    setMessage("");
    const picked = await open({ directory: true, multiple: false, title: "选择文件夹" });
    if (typeof picked !== "string") return;
    setFolder(picked);
    try {
      const list = await invoke<DirItem[]>("list_dir", { path: picked });
      setItems(list.filter((x) => !x.is_dir));
    } catch (e: any) {
      setError(String(e?.message ?? e));
    }
  };

  const files = items;
  const preview = files.map((f) => ({ from: f.name, to: newName(f.name, find, replaceWith, prefix) }));
  const changes = preview.filter((p) => p.from !== p.to);

  const apply = async () => {
    if (!folder || changes.length === 0) return;
    setBusy(true);
    setError("");
    setMessage("");
    try {
      const renamed = await invoke<string[]>("rename_batch", {
        folder,
        find,
        replaceWith,
        prefix,
      });
      setMessage(`已重命名 ${renamed.length} 个文件`);
      const list = await invoke<DirItem[]>("list_dir", { path: folder });
      setItems(list.filter((x) => !x.is_dir));
      setFind("");
      setReplaceWith("");
      setPrefix("");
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
          <h2>批量重命名</h2>
          <p>查找替换 + 统一前缀，执行前可预览</p>
        </div>
        <button className="btn ghost" onClick={choose}>选择文件夹…</button>
      </div>
      <div className="rename-wrap">
        <div className="card form-card">
          {folder ? <div className="path-line">{folder}</div> : <p className="muted">先选择一个文件夹</p>}
          <div className="form-grid">
            <div>
              <label>查找</label>
              <input className="input" value={find} onChange={(e) => setFind(e.target.value)} placeholder="原文件名中的文字" />
            </div>
            <div>
              <label>替换为</label>
              <input className="input" value={replaceWith} onChange={(e) => setReplaceWith(e.target.value)} placeholder="留空即删除" />
            </div>
            <div>
              <label>添加前缀</label>
              <input className="input" value={prefix} onChange={(e) => setPrefix(e.target.value)} placeholder="可选" />
            </div>
          </div>
          <div className="row gap" style={{ marginTop: 16 }}>
            <button className="btn primary" onClick={apply} disabled={busy || changes.length === 0}>
              {busy ? "执行中…" : `执行重命名（${changes.length} 个）`}
            </button>
            <button className="btn ghost" onClick={() => { setFind(""); setReplaceWith(""); setPrefix(""); setMessage(""); }}>
              重置
            </button>
          </div>
          {message && <div className="ok-box">{message}</div>}
          {error && <div className="error-box">{error}</div>}
          <div className="preview-table">
            {preview.length === 0 ? (
              <p className="muted">文件夹里没有文件</p>
            ) : (
              <table>
                <thead><tr><th>原文件名</th><th>新文件名</th></tr></thead>
                <tbody>
                  {preview.map((p, i) => (
                    <tr key={i} className={p.from !== p.to ? "changed" : ""}>
                      <td>{p.from}</td>
                      <td>{p.to}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
          </div>
        </div>
      </div>
    </div>
  );
}
