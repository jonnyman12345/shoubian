import { useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { open } from "@tauri-apps/plugin-dialog";

type Result = { path: string; log: string };

export default function VideoDownload() {
  const [url, setUrl] = useState("");
  const [outDir, setOutDir] = useState("");
  const [busy, setBusy] = useState(false);
  const [result, setResult] = useState<Result | null>(null);
  const [error, setError] = useState("");

  const chooseDir = async () => {
    const picked = await open({ directory: true, multiple: false, title: "选择保存文件夹" });
    if (typeof picked === "string") setOutDir(picked);
  };

  const download = async () => {
    if (!url.trim() || busy) return;
    setBusy(true);
    setError("");
    setResult(null);
    try {
      const r = await invoke<Result>("video_download", { url, outDir });
      setResult(r);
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
          <h2>视频下载</h2>
          <p>粘贴链接或分享文本，下载原始视频（yt-dlp）</p>
        </div>
      </div>
      <div className="pdf-wrap">
        <div className="card form-card">
          <label>视频链接 / 分享文本</label>
          <textarea
            className="input textarea"
            rows={4}
            value={url}
            placeholder="例如 https://www.youtube.com/watch?v=... 或整段分享文字"
            onChange={(e) => setUrl(e.target.value)}
          />
          <label style={{ marginTop: 14 }}>保存文件夹（留空 = 下载\手边视频）</label>
          <div className="row gap">
            <input className="input" value={outDir} onChange={(e) => setOutDir(e.target.value)} placeholder="默认 ~/Downloads/手边视频" />
            <button className="btn" onClick={chooseDir}>选择…</button>
          </div>
          <div className="row gap" style={{ marginTop: 16 }}>
            <button className="btn primary" onClick={download} disabled={busy || !url.trim()}>
              {busy ? "下载中…" : "开始下载"}
            </button>
            {busy && <span className="muted small">下载大视频可能需要几分钟，请保持窗口打开</span>}
          </div>
          {result && (
            <div className="ok-box">
              下载完成：{result.path}
            </div>
          )}
          {error && <div className="error-box">{error}</div>}
        </div>
        <div className="card note-card">
          <h3>说明</h3>
          <p className="muted">内置 yt-dlp；支持 YouTube、Bilibili、小红书、抖音等站点（以 yt-dlp 支持为准）。</p>
          <p className="muted">当前优先下载带声音的 MP4 单文件流，清晰度取决于站点提供的 progressive 格式。</p>
          <p className="muted">仅用于保存你有权保存的公开内容，请遵守平台条款与版权。</p>
        </div>
      </div>
    </div>
  );
}
