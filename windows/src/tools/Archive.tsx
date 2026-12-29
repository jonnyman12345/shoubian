import { useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { open, save } from "@tauri-apps/plugin-dialog";

export default function Archive() {
  const [files, setFiles] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");

  const chooseFiles = async () => {
    setError("");
    setMessage("");
    const picked = await open({ multiple: true, title: "选择要压缩的文件" });
    if (!picked) return;
    setFiles(Array.isArray(picked) ? picked : [picked]);
  };

  const createZip = async () => {
    if (files.length === 0) return;
    const out = await save({
      defaultPath: "压缩包.zip",
      filters: [{ name: "ZIP 压缩包", extensions: ["zip"] }],
    });
    if (typeof out !== "string") return;
    setBusy(true);
    setError("");
    setMessage("");
    try {
      const count = await invoke<number>("zip_create", { paths: files, out });
      setMessage(`已压缩 ${count} 个文件 → ${out}`);
      setFiles([]);
    } catch (e: any) {
      setError(String(e?.message ?? e));
    } finally {
      setBusy(false);
    }
  };

  const extractZip = async () => {
    setError("");
    setMessage("");
    const picked = await open({
      multiple: false,
      title: "选择要解压的 ZIP",
      filters: [{ name: "ZIP 压缩包", extensions: ["zip"] }],
    });
    if (typeof picked !== "string") return;
    const dest = await open({ directory: true, multiple: false, title: "选择解压到哪个文件夹" });
    if (typeof dest !== "string") return;
    setBusy(true);
    try {
      const count = await invoke<number>("unzip_to", { archive: picked, dest });
      setMessage(`已解压 ${count} 个文件 → ${dest}`);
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
          <h2>压缩解压</h2>
          <p>ZIP 压缩与解压，全部本机处理</p>
        </div>
      </div>
      <div className="pdf-wrap">
        <div className="card form-card">
          <h3 style={{ fontSize: 15, marginBottom: 10 }}>压缩为 ZIP</h3>
          <div className="row gap" style={{ flexWrap: "wrap" }}>
            <button className="btn" onClick={chooseFiles}>选择文件…</button>
            <span className="muted small">{files.length ? `已选 ${files.length} 个文件` : "还没有选择文件"}</span>
          </div>
          {files.length > 0 && (
            <ul className="file-list">
              {files.map((f) => (
                <li key={f}>
                  <span className="file-name">{f.split(/[\\/]/).pop()}</span>
                  <button className="icon-btn" onClick={() => setFiles((prev) => prev.filter((x) => x !== f))}>×</button>
                </li>
              ))}
            </ul>
          )}
          <button className="btn primary" style={{ marginTop: 14 }} onClick={createZip} disabled={busy || files.length === 0}>
            {busy ? "处理中…" : "压缩并保存…"}
          </button>

          <div className="divider" style={{ margin: "22px 0 18px" }} />

          <h3 style={{ fontSize: 15, marginBottom: 10 }}>解压 ZIP</h3>
          <p className="muted small" style={{ marginTop: 0 }}>选择 ZIP 文件，再选择目标文件夹；会阻止路径穿越。</p>
          <button className="btn" onClick={extractZip} disabled={busy}>选择 ZIP 并解压…</button>

          {message && <div className="ok-box">{message}</div>}
          {error && <div className="error-box">{error}</div>}
        </div>
        <div className="card note-card">
          <h3>说明</h3>
          <p className="muted">当前支持 ZIP 格式；7z / RAR / tar 等后续版本接入 7-Zip 组件。</p>
          <p className="muted">压缩包内保留原文件名；重名会自动加序号。</p>
        </div>
      </div>
    </div>
  );
}
