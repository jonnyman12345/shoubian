import { useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { open, save } from "@tauri-apps/plugin-dialog";

type Mode = "mp4" | "compress" | "trim" | "mp3" | "mute" | "pauses" | "subtitle" | "watermark" | "review";

const MODES: { id: Mode; name: string; desc: string; ext: string }[] = [
  { id: "pauses", name: "去停顿", desc: "自动剪掉静音停顿", ext: "mp4" },
  { id: "subtitle", name: "字幕烧录", desc: "把 SRT 字幕压进画面", ext: "mp4" },
  { id: "watermark", name: "文字水印", desc: "叠加自定义文字水印", ext: "mp4" },
  { id: "review", name: "审片", desc: "响度/黑屏/冻结/静音检测", ext: "" },
  { id: "mp4", name: "转为 MP4", desc: "H.264 + AAC，兼容性最好", ext: "mp4" },
  { id: "compress", name: "压缩视频", desc: "CRF 27，体积更小", ext: "mp4" },
  { id: "trim", name: "截取片段", desc: "从指定时间截取 N 秒", ext: "mp4" },
  { id: "mp3", name: "提取音频", desc: "导出 MP3 192kbps", ext: "mp3" },
  { id: "mute", name: "去掉声音", desc: "保留画面，快速去音轨", ext: "mp4" },
];

type ReviewResult = {
  duration: number;
  lufs: number | null;
  black_seconds: number;
  black_count: number;
  freeze_seconds: number;
  freeze_count: number;
  silence_seconds: number;
};

export default function VideoCut() {
  const [input, setInput] = useState("");
  const [mode, setMode] = useState<Mode>("pauses");
  const [start, setStart] = useState("0");
  const [duration, setDuration] = useState("10");
  const [srt, setSrt] = useState("");
  const [wmText, setWmText] = useState("");
  const [wmSize, setWmSize] = useState("36");
  const [wmPos, setWmPos] = useState("右下");
  const [threshold, setThreshold] = useState("-35");
  const [minSilence, setMinSilence] = useState("0.6");
  const [padding, setPadding] = useState("0.08");
  const [busy, setBusy] = useState(false);
  const [output, setOutput] = useState("");
  const [review, setReview] = useState<ReviewResult | null>(null);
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
      setReview(null);
      setError("");
    }
  };

  const chooseSrt = async () => {
    const picked = await open({ multiple: false, title: "选择 SRT 字幕", filters: [{ name: "SRT 字幕", extensions: ["srt"] }] });
    if (typeof picked === "string") setSrt(picked);
  };

  const run = async () => {
    if (!input || busy) return;
    setError("");
    setOutput("");
    setReview(null);
    if (mode === "review") {
      setBusy(true);
      try {
        setReview(await invoke<ReviewResult>("video_review", { input }));
      } catch (e: any) {
        setError(String(e?.message ?? e));
      } finally {
        setBusy(false);
      }
      return;
    }
    if (mode === "subtitle" && !srt) {
      setError("请先选择 SRT 字幕文件");
      return;
    }
    if (mode === "watermark" && !wmText.trim()) {
      setError("请输入水印文字");
      return;
    }
    const m = MODES.find((x) => x.id === mode)!;
    const base = input.split(/[\\/]/).pop()!.replace(/\.[^.]+$/, "");
    const out = await save({
      defaultPath: `${base}_${m.name}.${m.ext}`,
      filters: [{ name: m.ext.toUpperCase(), extensions: [m.ext] }],
    });
    if (typeof out !== "string") return;
    setBusy(true);
    try {
      if (mode === "pauses") {
        const r = await invoke<{ output: string; segments: number; kept_seconds: number; removed_seconds: number }>("video_cut_pauses", {
          input,
          output: out,
          thresholdDb: Number(threshold),
          minSilence: Number(minSilence),
          padding: Number(padding),
        });
        setOutput(`${r.output}（去掉 ${r.removed_seconds.toFixed(1)} 秒，保留 ${r.segments} 段 / ${r.kept_seconds.toFixed(1)} 秒）`);
      } else if (mode === "subtitle") {
        setOutput(await invoke<string>("video_burn_subtitle", { input, output: out, srt }));
      } else if (mode === "watermark") {
        setOutput(await invoke<string>("video_watermark", { input, output: out, text: wmText, fontSize: Number(wmSize) || 36, position: wmPos }));
      } else {
        setOutput(await invoke<string>("video_process", {
          input,
          output: out,
          mode,
          start: mode === "trim" ? start : null,
          duration: mode === "trim" ? duration : null,
        }));
      }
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
          <p>去停顿 · 字幕 · 水印 · 审片 · 转码 · 压缩 · 截取 · 音频</p>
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

          {mode === "pauses" && (
            <div className="form-grid" style={{ marginTop: 14 }}>
              <div>
                <label>静音阈值（dB）</label>
                <input className="input" value={threshold} onChange={(e) => setThreshold(e.target.value.replace(/[^\d.-]/g, ""))} />
              </div>
              <div>
                <label>最短停顿（秒）</label>
                <input className="input" value={minSilence} onChange={(e) => setMinSilence(e.target.value.replace(/[^\d.]/g, ""))} />
              </div>
              <div>
                <label>前后保留（秒）</label>
                <input className="input" value={padding} onChange={(e) => setPadding(e.target.value.replace(/[^\d.]/g, ""))} />
              </div>
            </div>
          )}

          {mode === "subtitle" && (
            <div className="row gap" style={{ marginTop: 14 }}>
              <button className="btn" onClick={chooseSrt}>选择 SRT…</button>
              <span className="file-name">{srt || "还没有选择字幕"}</span>
            </div>
          )}

          {mode === "watermark" && (
            <>
              <label style={{ marginTop: 14 }}>水印文字</label>
              <input className="input" value={wmText} onChange={(e) => setWmText(e.target.value)} placeholder="例如：手边 · 2026" />
              <div className="form-grid" style={{ marginTop: 12 }}>
                <div>
                  <label>字号</label>
                  <input className="input" value={wmSize} onChange={(e) => setWmSize(e.target.value.replace(/[^\d]/g, ""))} />
                </div>
                <div>
                  <label>位置</label>
                  <select className="input" value={wmPos} onChange={(e) => setWmPos(e.target.value)}>
                    {["右下", "左下", "右上", "左上", "居中"].map((p) => <option key={p}>{p}</option>)}
                  </select>
                </div>
                <div />
              </div>
            </>
          )}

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
              {busy ? "处理中…" : mode === "review" ? "开始审片" : "选择输出文件并开始"}
            </button>
            {busy && <span className="muted small">视频越长耗时越久，请保持窗口打开</span>}
          </div>
          {output && <div className="ok-box">完成：{output}</div>}
          {error && <div className="error-box">{error}</div>}
          {review && (
            <div className="review-box">
              <div className="review-grid">
                <div><span>时长</span><b>{review.duration.toFixed(1)} 秒</b></div>
                <div><span>响度</span><b>{review.lufs != null ? `${review.lufs.toFixed(1)} LUFS` : "—"}</b></div>
                <div><span>黑屏</span><b>{review.black_count} 段 / {review.black_seconds.toFixed(1)} 秒</b></div>
                <div><span>冻结</span><b>{review.freeze_count} 段 / {review.freeze_seconds.toFixed(1)} 秒</b></div>
                <div><span>静音</span><b>{review.silence_seconds.toFixed(1)} 秒</b></div>
              </div>
              <p className="muted small" style={{ marginTop: 10 }}>
                {review.black_count === 0 && review.freeze_count === 0 && review.silence_seconds < 3
                  ? "结论：未发现明显问题，可以直接发。"
                  : "结论：发现需要留意的地方，建议回看对应片段。"}
              </p>
            </div>
          )}
        </div>
        <div className="card note-card">
          <h3>说明</h3>
          <p className="muted">去停顿按静音段裁剪并重编码；字幕需要 SRT（UTF-8）；水印文字会叠加在画面上。</p>
          <p className="muted">审片使用 ffmpeg ebur128 / blackdetect / freezedetect / silencedetect，仅给出检测值。</p>
          <p className="muted">全部基于内置 ffmpeg，本机处理。</p>
        </div>
      </div>
    </div>
  );
}
