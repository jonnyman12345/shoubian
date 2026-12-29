import { useRef, useState } from "react";

export default function ScreenColor() {
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const [hasImage, setHasImage] = useState(false);
  const [picked, setPicked] = useState<{ hex: string; r: number; g: number; b: number } | null>(null);
  const [history, setHistory] = useState<string[]>([]);
  const [error, setError] = useState("");

  const draw = (source: CanvasImageSource, w: number, h: number) => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const maxW = 900;
    const scale = Math.min(1, maxW / w);
    canvas.width = Math.round(w * scale);
    canvas.height = Math.round(h * scale);
    const ctx = canvas.getContext("2d")!;
    ctx.drawImage(source, 0, 0, canvas.width, canvas.height);
    setHasImage(true);
    setPicked(null);
    setError("");
  };

  const capture = async () => {
    setError("");
    try {
      const stream = await (navigator.mediaDevices as any).getDisplayMedia({ video: true });
      const video = document.createElement("video");
      video.srcObject = stream;
      await video.play();
      await new Promise((r) => setTimeout(r, 250));
      draw(video, video.videoWidth, video.videoHeight);
      stream.getTracks().forEach((t: any) => t.stop());
    } catch {
      setError("无法直接截屏（系统可能限制），请上传截图或按 Win+Shift+S 截图后上传。");
    }
  };

  const pickFile = (f: File | null) => {
    if (!f) return;
    const img = new Image();
    img.onload = () => draw(img, img.naturalWidth, img.naturalHeight);
    img.src = URL.createObjectURL(f);
  };

  const onClick = (e: React.MouseEvent<HTMLCanvasElement>) => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const rect = canvas.getBoundingClientRect();
    const x = Math.floor(((e.clientX - rect.left) / rect.width) * canvas.width);
    const y = Math.floor(((e.clientY - rect.top) / rect.height) * canvas.height);
    const data = canvas.getContext("2d")!.getImageData(x, y, 1, 1).data;
    const [r, g, b] = [data[0], data[1], data[2]];
    const hex = `#${[r, g, b].map((v) => v.toString(16).padStart(2, "0")).join("").toUpperCase()}`;
    setPicked({ hex, r, g, b });
    setHistory((prev) => [hex, ...prev.filter((x) => x !== hex)].slice(0, 10));
  };

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>屏幕取色</h2>
          <p>截屏或上传图片，点击画面取色</p>
        </div>
      </div>
      <div className="pdf-wrap">
        <div className="card form-card">
          <div className="row gap" style={{ flexWrap: "wrap" }}>
            <button className="btn primary" onClick={capture}>截屏取色</button>
            <label className="btn" style={{ margin: 0 }}>
              上传图片…
              <input type="file" accept="image/*" style={{ display: "none" }} onChange={(e) => pickFile(e.target.files?.[0] ?? null)} />
            </label>
            {picked && (
              <button className="btn" onClick={() => navigator.clipboard.writeText(picked.hex)}>复制 {picked.hex}</button>
            )}
          </div>
          {error && <div className="error-box">{error}</div>}
          {!hasImage && <p className="muted" style={{ marginTop: 14 }}>还没有画面；点击「截屏取色」或上传一张图片。</p>}
          <canvas ref={canvasRef} className="color-canvas" onClick={onClick} style={{ display: hasImage ? "block" : "none" }} />
          {picked && (
            <div className="picked-row">
              <span className="color-swatch" style={{ background: picked.hex }} />
              <div>
                <div className="picked-hex">{picked.hex}</div>
                <div className="muted small">RGB({picked.r}, {picked.g}, {picked.b})</div>
              </div>
            </div>
          )}
        </div>
        <div className="card note-card">
          <h3>最近取色</h3>
          {history.length === 0 ? <p className="muted">还没有记录</p> : (
            <div className="history-colors">
              {history.map((h) => (
                <button key={h} className="history-color" title={h} onClick={() => navigator.clipboard.writeText(h)}>
                  <span style={{ background: h }} />
                  <em>{h}</em>
                </button>
              ))}
            </div>
          )}
          <p className="muted small" style={{ marginTop: 12 }}>点击画布任意位置取色，最近 10 个颜色保存在当前页面。</p>
        </div>
      </div>
    </div>
  );
}
