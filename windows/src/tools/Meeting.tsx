import { useRef, useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { saveBytes } from "../lib/save";

export default function Meeting() {
  const [baseUrl, setBaseUrl] = useState("https://api.openai.com/v1");
  const [model, setModel] = useState("whisper-1");
  const [apiKey, setApiKey] = useState("");
  const [showConfig, setShowConfig] = useState(false);
  const [recording, setRecording] = useState(false);
  const [audioName, setAudioName] = useState("");
  const audioBlob = useRef<Blob | null>(null);
  const recorder = useRef<MediaRecorder | null>(null);
  const chunks = useRef<Blob[]>([]);
  const [busy, setBusy] = useState(false);
  const [text, setText] = useState("");
  const [error, setError] = useState("");
  const [message, setMessage] = useState("");

  const saveConfig = () => {
    localStorage.setItem("shoubian.meeting.config", JSON.stringify({ baseUrl, model, apiKey }));
    setShowConfig(false);
  };

  const startRecord = async () => {
    setError("");
    setMessage("");
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ audio: true });
      chunks.current = [];
      const mr = new MediaRecorder(stream);
      mr.ondataavailable = (e) => e.data.size > 0 && chunks.current.push(e.data);
      mr.onstop = () => {
        const blob = new Blob(chunks.current, { type: "audio/webm" });
        audioBlob.current = blob;
        setAudioName("会议录音.webm");
        stream.getTracks().forEach((t) => t.stop());
      };
      mr.start();
      recorder.current = mr;
      setRecording(true);
    } catch (e: any) {
      setError(`无法使用麦克风：${e?.message ?? e}`);
    }
  };

  const stopRecord = () => {
    recorder.current?.stop();
    setRecording(false);
  };

  const pickFile = (f: File | null) => {
    if (!f) return;
    audioBlob.current = f;
    setAudioName(f.name);
    setText("");
    setError("");
  };

  const transcribe = async () => {
    if (!audioBlob.current) return;
    setBusy(true);
    setError("");
    setMessage("");
    try {
      const bytes = new Uint8Array(await audioBlob.current.arrayBuffer());
      const result = await invoke<string>("transcribe_audio", {
        baseUrl,
        model,
        apiKey,
        filename: audioName || "audio.webm",
        audio: Array.from(bytes),
      });
      setText(result);
      setMessage("转写完成");
    } catch (e: any) {
      setError(String(e?.message ?? e));
    } finally {
      setBusy(false);
    }
  };

  const save = async () => {
    try {
      const path = await saveBytes(new TextEncoder().encode(text), "会议纪要.md", [{ name: "Markdown", extensions: ["md"] }]);
      if (path) setMessage(`已保存 → ${path}`);
    } catch (e: any) {
      setError(String(e?.message ?? e));
    }
  };

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>会议纪要</h2>
          <p>录音或上传音频 → 转写文字 → 编辑保存 Markdown</p>
        </div>
        <button className="btn ghost" onClick={() => setShowConfig((v) => !v)}>转写接口设置</button>
      </div>
      {showConfig && (
        <div className="card form-card" style={{ marginBottom: 16 }}>
          <div className="form-grid">
            <div>
              <label>接口地址（OpenAI 兼容）</label>
              <input className="input" value={baseUrl} onChange={(e) => setBaseUrl(e.target.value)} />
            </div>
            <div>
              <label>转写模型</label>
              <input className="input" value={model} onChange={(e) => setModel(e.target.value)} />
            </div>
            <div>
              <label>API Key（仅保存本机）</label>
              <input className="input" type="password" value={apiKey} onChange={(e) => setApiKey(e.target.value)} />
            </div>
          </div>
          <div className="row gap" style={{ marginTop: 12 }}>
            <button className="btn primary" onClick={saveConfig}>保存设置</button>
            <span className="muted small">走 /audio/transcriptions 接口（Whisper 等）</span>
          </div>
        </div>
      )}
      <div className="pdf-wrap">
        <div className="card form-card">
          <div className="row gap" style={{ flexWrap: "wrap" }}>
            {!recording ? (
              <button className="btn primary" onClick={startRecord}>开始录音</button>
            ) : (
              <button className="btn" onClick={stopRecord}>停止录音</button>
            )}
            <label className="btn" style={{ margin: 0 }}>
              选择音频文件…
              <input type="file" accept="audio/*,.mp3,.wav,.m4a,.webm" style={{ display: "none" }} onChange={(e) => pickFile(e.target.files?.[0] ?? null)} />
            </label>
            <span className="muted small">{audioName || "还没有音频"}</span>
          </div>
          <div className="row gap" style={{ marginTop: 14 }}>
            <button className="btn primary" onClick={transcribe} disabled={busy || !audioName}>
              {busy ? "转写中…" : "开始转写"}
            </button>
            <button className="btn" onClick={save} disabled={!text}>保存 Markdown…</button>
          </div>
          {message && <div className="ok-box">{message}</div>}
          {error && <div className="error-box">{error}</div>}
          <label style={{ marginTop: 16 }}>转写结果（可编辑）</label>
          <textarea className="input textarea" rows={16} value={text} onChange={(e) => setText(e.target.value)} placeholder="转写文字会显示在这里" />
        </div>
        <div className="card note-card">
          <h3>说明</h3>
          <p className="muted">先用「转写接口设置」填好兼容 OpenAI 的 /audio/transcriptions 接口与 Key（例如 whisper-1）。</p>
          <p className="muted">本版本是接口转写，不是本机离线模型；录音不会上传，除非你点「开始转写」。</p>
          <p className="muted">当前不自动生成摘要；转写后可自行编辑并保存 Markdown。</p>
        </div>
      </div>
    </div>
  );
}
