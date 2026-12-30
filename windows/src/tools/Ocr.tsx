import { useEffect, useRef, useState } from "react";
import { createWorker } from "tesseract.js";

const isAndroid = /Android/i.test(navigator.userAgent);

export default function Ocr() {
  const [lang, setLang] = useState("chi_sim+eng");
  const [preview, setPreview] = useState("");
  const [text, setText] = useState("");
  const [busy, setBusy] = useState(false);
  const [progress, setProgress] = useState("");
  const [error, setError] = useState("");
  const [camOpen, setCamOpen] = useState(false);
  const [camErr, setCamErr] = useState("");
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const workerRef = useRef<any>(null);

  const stopCam = () => {
    streamRef.current?.getTracks().forEach((t) => t.stop());
    streamRef.current = null;
  };

  useEffect(() => {
    if (!camOpen) return;
    let cancelled = false;
    setCamErr("");
    navigator.mediaDevices
      .getUserMedia({ video: { facingMode: { ideal: "environment" } }, audio: false })
      .then(async (s) => {
        if (cancelled) {
          s.getTracks().forEach((t) => t.stop());
          return;
        }
        streamRef.current = s;
        if (videoRef.current) {
          videoRef.current.srcObject = s;
          await videoRef.current.play().catch(() => {});
        }
      })
      .catch((e: any) => setCamErr(`相机不可用：${e?.message ?? e}`));
    return () => {
      cancelled = true;
      stopCam();
    };
  }, [camOpen]);

  const shoot = () => {
    const v = videoRef.current;
    if (!v || !v.videoWidth) return;
    const c = document.createElement("canvas");
    c.width = v.videoWidth;
    c.height = v.videoHeight;
    c.getContext("2d")!.drawImage(v, 0, 0, c.width, c.height);
    const data = c.toDataURL("image/jpeg", 0.92);
    stopCam();
    setCamOpen(false);
    setPreview(data);
    setText("");
    setError("");
  };

  useEffect(() => {
    const onPaste = (e: ClipboardEvent) => {
      const items = e.clipboardData?.items || [];
      for (const it of items) {
        if (it.type.startsWith("image/")) {
          const file = it.getAsFile();
          if (file) {
            setPreview(URL.createObjectURL(file));
            setText("");
            setError("");
          }
        }
      }
    };
    window.addEventListener("paste", onPaste);
    return () => window.removeEventListener("paste", onPaste);
  }, []);

  const recognize = async (image: string) => {
    if (!image || busy) return;
    setBusy(true);
    setError("");
    setText("");
    setProgress("正在加载识别引擎…");
    try {
      if (workerRef.current) {
        await workerRef.current.terminate();
        workerRef.current = null;
      }
      const worker = await createWorker(lang, 1, {
        logger: (m: any) => {
          if (m.status === "recognizing text") {
            setProgress(`识别中 ${Math.round((m.progress || 0) * 100)}%`);
          } else if (m.status) {
            setProgress(String(m.status));
          }
        },
      });
      workerRef.current = worker;
      const result = await worker.recognize(image);
      setText(result.data.text.trim());
      setProgress("识别完成");
    } catch (e: any) {
      setError(`识别失败：${e?.message ?? e}（首次使用需要联网下载语言数据）`);
    } finally {
      setBusy(false);
    }
  };

  const pick = (f: File | null) => {
    if (!f) return;
    setPreview(URL.createObjectURL(f));
    setText("");
    setError("");
  };

  const capture = async () => {
    setError("");
    try {
      const stream = await (navigator.mediaDevices as any).getDisplayMedia({ video: true });
      const video = document.createElement("video");
      video.srcObject = stream;
      await video.play();
      await new Promise((r) => setTimeout(r, 300));
      const canvas = document.createElement("canvas");
      canvas.width = video.videoWidth;
      canvas.height = video.videoHeight;
      canvas.getContext("2d")!.drawImage(video, 0, 0);
      stream.getTracks().forEach((t: any) => t.stop());
      setPreview(canvas.toDataURL("image/png"));
    } catch (e: any) {
      setError("无法直接截屏（系统或 WebView 限制），请用 Win+Shift+S 截图后按 Ctrl+V 粘贴。");
    }
  };

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>OCR 识字</h2>
          <p>{isAndroid ? "拍照或选择图片识别文字" : "图片、截图或剪贴板图片识别文字"}</p>
        </div>
      </div>
      <div className="ocr-wrap">
        <div className="card form-card">
          <div className="row gap" style={{ flexWrap: "wrap" }}>
            <label className="btn" style={{ margin: 0 }}>
              选择图片…
              <input type="file" accept="image/*" style={{ display: "none" }} onChange={(e) => pick(e.target.files?.[0] ?? null)} />
            </label>
            <select className="input" style={{ width: 190 }} value={lang} onChange={(e) => setLang(e.target.value)}>
              <option value="chi_sim+eng">简体中文 + 英文</option>
              <option value="chi_sim">简体中文</option>
              <option value="eng">英文</option>
            </select>
            {isAndroid ? (
              <button className="btn" onClick={() => setCamOpen(true)}>📷 拍照</button>
            ) : (
              <button className="btn" onClick={capture}>截屏（Win+Shift+S 更稳）</button>
            )}
            <button className="btn primary" onClick={() => recognize(preview)} disabled={busy || !preview}>
              {busy ? "识别中…" : "开始识别"}
            </button>
          </div>
          {progress && <div className="muted small" style={{ marginTop: 8 }}>{progress}</div>}
          {error && <div className="error-box">{error}</div>}
          {preview && <img src={preview} alt="预览" className="ocr-preview" />}
          <p className="muted small">
            {isAndroid ? "首次识别需要联网下载 tesseract 语言数据（约 20MB）。" : "支持 Ctrl+V 直接粘贴截图；首次识别需要联网下载 tesseract 语言数据（约 20MB）。"}
          </p>
        </div>
        <div className="card form-card">
          <label>识别结果</label>
          <textarea className="input textarea" rows={14} value={text} onChange={(e) => setText(e.target.value)} placeholder="识别结果会显示在这里" />
          <div className="row gap" style={{ marginTop: 10 }}>
            <button className="btn" onClick={() => navigator.clipboard.writeText(text)} disabled={!text}>复制文字</button>
          </div>
        </div>
      </div>
      {camOpen && (
        <div className="idphoto-cam ocr-cam">
          <video ref={videoRef} className="idphoto-cam-video" autoPlay playsInline muted />
          <button className="idphoto-cam-cancel" onClick={() => setCamOpen(false)}>
            取消
          </button>
          {camErr && <div className="idphoto-cam-err">{camErr}</div>}
          <div className="idphoto-cam-bottom">
            <button className="idphoto-cam-shutter" onClick={shoot} aria-label="拍照" />
          </div>
        </div>
      )}
    </div>
  );
}
