import { useEffect, useState } from "react";
import QRCode from "qrcode";
import { dataUrlToBytes, saveBytes } from "../lib/save";

export default function QrCodeTool() {
  const [text, setText] = useState("https://example.com");
  const [size, setSize] = useState(512);
  const [dataUrl, setDataUrl] = useState("");
  const [error, setError] = useState("");
  const [saved, setSaved] = useState("");

  useEffect(() => {
    let alive = true;
    if (!text.trim()) {
      setDataUrl("");
      return;
    }
    QRCode.toDataURL(text, { width: size, margin: 2, errorCorrectionLevel: "M" })
      .then((url) => {
        if (alive) {
          setDataUrl(url);
          setError("");
        }
      })
      .catch((e) => {
        if (alive) setError(String(e?.message ?? e));
      });
    return () => {
      alive = false;
    };
  }, [text, size]);

  const save = async () => {
    if (!dataUrl) return;
    setSaved("");
    try {
      const bytes = await dataUrlToBytes(dataUrl);
      const path = await saveBytes(bytes, `二维码-${Date.now()}.png`, [{ name: "PNG 图片", extensions: ["png"] }]);
      if (path) setSaved(path);
    } catch (e: any) {
      setError(String(e?.message ?? e));
    }
  };

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>二维码</h2>
          <p>把文字或链接生成二维码，保存为 PNG</p>
        </div>
      </div>
      <div className="qr-wrap">
        <div className="card form-card">
          <label>内容</label>
          <textarea
            className="input textarea"
            value={text}
            onChange={(e) => setText(e.target.value)}
            placeholder="输入文字或链接"
            rows={6}
          />
          <label style={{ marginTop: 16 }}>尺寸</label>
          <div className="seg">
            {[256, 512, 768, 1024].map((s) => (
              <button
                key={s}
                className={"seg-btn" + (size === s ? " active" : "")}
                onClick={() => setSize(s)}
              >
                {s}
              </button>
            ))}
          </div>
          <button className="btn primary" style={{ marginTop: 18 }} onClick={save} disabled={!dataUrl}>
            保存 PNG…
          </button>
          {saved && <div className="ok-box">已保存：{saved}</div>}
          {error && <div className="error-box">{error}</div>}
        </div>
        <div className="card qr-preview">
          {dataUrl ? <img src={dataUrl} alt="二维码预览" /> : <p className="muted">输入内容后显示预览</p>}
          <p className="muted small">{size} × {size} px</p>
        </div>
      </div>
    </div>
  );
}
