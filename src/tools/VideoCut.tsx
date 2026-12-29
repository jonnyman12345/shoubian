import { useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { open, save } from "@tauri-apps/plugin-dialog";

type Mode = "mp4" | "compress" | "mp3" | "trim" | "mute";

const MODES: { id: Mode; name: string; desc: string; ext: string }[] = [
  { id: "mp4", name: "转为 MP4", desc: "H.264 + AAC，兼容性最好", ext: "mp4" },
  { id: "compress", name: "压缩视频", desc: "CRF 27，体积更小", ext: "mp4" },
  { id: "trim", name: "截取片段", desc: "从指定时间截取 N 秒", ext: "mp4" },
  { id: "mp3", name: "提取音频", desc: "导出 MP3 192kbps", ext: "mp3" },
  { id: "mute", name: "去掉声音", desc: "保留画面，快速去音轨", ext: "mp4" },
];

export default function VideoCut() {
  const [input, setInput] = useState("");
  const [mode, setMode] = useState<Mode>("mp4");
  const [start, setStart] = useState("0");
  const [duration, setDuration] = useState("10");
  const [busy, setBusy] = useState(false);
  const [output, setOutput] = useState("");
  const [error, setError] = useState("");

  const choose = async () => {
    const picked = await open({
      multiple: false,
      title: "选择视频",
      filters: [{ name: "视频", extensions: ["mp4", "mov", "mkv", "avi", "webm", "m4v", "ts"] }],
    });
    if (typeof picked === "string") {
      setInput(picked);
      setOutput("");
      setError("");
    }
  };

  const run = async () => {
    if (!input || busy) return;
    const m = MODES.find((x) => x.id === mode)!;
    const base = input.split(/[\\/]/).pop()!.replace(/\.[^.]+$/, "");
    const out = await save({
      defaultPath: `${base}_${m.name}.${m.ext}`,
      filters: [{ name: m.ext.toUpperCase(), extensions: [m.ext] }],
    });
    if (typeof out !== "string") return;
    setBusy(true);
    setError("");
    setOutput("");
    try {
      const path = await invoke<string>("video_process", {
        input,
        output: out,
        mode,
        start: mode === "trim" ? start : null,
        duration: mode === "trim" ? duration : null,
      });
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
          <h2>视频快剪</h2>
          <p>转 MP4 · 压缩 · 截取片段 · 提取音频 · 去声音（ffmpeg）</p>
        </div>
      </div>
      <div className="pdf-wrap">
        <div className="card form-card">
          <div className="row gap">
            <button className="btn" onClick={choose}>选择视频…</button>
            <span className="file-name">{input || "还没有选择视频"}</span>
          </div>
          <div className="seg-grid" style={{ marginTop: 16 }}>
            {MODES.map((m) => (
              <button
                key={m.id}
                className={"mode-card" + (mode === m.id ? " active" : "")}
                onClick={() => setMode(m.id)}
              >
                <b>{m.name}</b>
                <span>{m.desc}</span>
              </button>
            ))}
          </div>
          {mode === "trim" && (
            <div className="form-grid" style={{ marginTop: 14 }}>
              <div>
                <label>开始时间（秒）</label>
                <input className="input" value={start} onChange={(e) => setStart(e.target.value.replace(/[^\d.]/g, ""))} />
              </div>
              <div>
                <label>截取时长（秒）</label>
                <input className="input" value={duration} onChange={(e) => setDuration(e.target.value.replace(/[^\d.]/g, ""))} />
              </div>
              <div />
            </div>
          )}
          <div className="row gap" style={{ marginTop: 16 }}>
            <button className="btn primary" onClick={run} disabled={busy || !input}>
              {busy ? "处理中…" : "选择输出文件并开始"}
            </button>
            {busy && <span className="muted small">视频越长耗时越久，请保持窗口打开</span>}
          </div>
          {output && <div className="ok-box">完成：{output}</div>}
          {error && <div className="error-box">{error}</div>}
        </div>
        <div className="card note-card">
          <h3>说明</h3>
          <p className="muted">基于内置 ffmpeg；当前提供转码、压缩、截取、提取音频、去声音。</p>
          <p className="muted">去停顿、字幕烧录、水印、审片等完整快剪功能会在后续版本加入。</p>
        </div>
      </div>
    </div>
  );
}
