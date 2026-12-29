import { useRef, useState } from "react";
import { removeBackground } from "@imgly/background-removal";
import { saveBytes } from "../lib/save";

const SPECS = [
  { id: "one", name: "一寸 25×35mm", w: 295, h: 413 },
  { id: "small", name: "小一寸 22×32mm", w: 260, h: 378 },
  { id: "two", name: "二寸 35×49mm", w: 413, h: 579 },
  { id: "us", name: "美国 2×2in", w: 600, h: 600 },
];

const BGS = [
  { id: "white", name: "白底", color: "#FFFFFF" },
  { id: "blue", name: "蓝底", color: "#438EDB" },
  { id: "red", name: "红底", color: "#D9001B" },
  { id: "gray", name: "灰底", color: "#E5E7EB" },
];

export default function IDPhoto() {
  const [srcUrl, setSrcUrl] = useState("");
  const [cutUrl, setCutUrl] = useState("");
  const [specId, setSpecId] = useState("one");
  const [bg, setBg] = useState("white");
  const [zoom, setZoom] = useState(1.1);
  const [offsetY, setOffsetY] = useState(0);
  const [busy, setBusy] = useState(false);
  const [progress, setProgress] = useState("");
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");
  const imgRef = useRef<HTMLImageElement | null>(null);
  const fileRef = useRef<File | null>(null);

  const pick = (f: File | null) => {
    if (!f) return;
    fileRef.current = f;
    setSrcUrl(URL.createObjectURL(f));
    setCutUrl("");
    setMessage("");
    setError("");
    setProgress("");
  };

  const removeBg = async () => {
    const f = fileRef.current;
    if (!f) return;
    setBusy(true);
    setError("");
    setMessage("");
    setProgress("正在加载抠图模型（首次约需联网下载）…");
    try {
      const small = await downscale(f, 900);
      const blob = await removeBackground(small, {
        progress: (key: string, current: number, total: number) => {
          if (total > 0) setProgress(`${key} ${Math.round((current / total) * 100)}%`);
          else setProgress(key);
        },
      } as any);
      const url = URL.createObjectURL(blob);
      setCutUrl(url);
      setSrcUrl(url);
      setMessage("背景已去除");
    } catch (e: any) {
      setError(`抠图失败：${e?.message ?? e}（首次需要联网下载模型；失败时可直接用原图裁剪）`);
    } finally {
      setBusy(false);
      setProgress("");
    }
  };

  const render = async (): Promise<Blob | null> => {
    const img = imgRef.current;
    const spec = SPECS.find((s) => s.id === specId)!;
    const bgc = BGS.find((b) => b.id === bg)!.color;
    if (!img) return null;
    const canvas = document.createElement("canvas");
    canvas.width = spec.w;
    canvas.height = spec.h;
    const ctx = canvas.getContext("2d")!;
    ctx.fillStyle = bgc;
    ctx.fillRect(0, 0, spec.w, spec.h);
    const scale = Math.max(spec.w / img.naturalWidth, spec.h / img.naturalHeight) * zoom;
    const dw = img.naturalWidth * scale;
    const dh = img.naturalHeight * scale;
    const dx = (spec.w - dw) / 2;
    const dy = (spec.h - dh) / 2 + offsetY * spec.h;
    ctx.drawImage(img, dx, dy, dw, dh);
    return new Promise((resolve) => canvas.toBlob((b) => resolve(b), "image/jpeg", 0.95));
  };

  const save = async () => {
    setError("");
    setMessage("");
    try {
      const blob = await render();
      if (!blob) {
        setError("请先选择照片");
        return;
      }
      const bytes = new Uint8Array(await blob.arrayBuffer());
      const path = await saveBytes(bytes, `证件照_${SPECS.find((s) => s.id === specId)!.name.split(" ")[0]}.jpg`, [
        { name: "JPEG", extensions: ["jpg"] },
      ]);
      if (path) setMessage(`已保存 → ${path}`);
    } catch (e: any) {
      setError(String(e?.message ?? e));
    }
  };

  const spec = SPECS.find((s) => s.id === specId)!;

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>证件照</h2>
          <p>去背景、换底色、按规格裁剪导出</p>
        </div>
      </div>
      <div className="pdf-wrap">
        <div className="card form-card">
          <label className="dropzone">
            <input type="file" accept="image/*" onChange={(e) => pick(e.target.files?.[0] ?? null)} />
            <span>{srcUrl ? "点击更换照片" : "点击选择一张人像照片"}</span>
          </label>
          {srcUrl && (
            <>
              <div className="row gap" style={{ marginTop: 14, flexWrap: "wrap" }}>
                <button className="btn primary" onClick={() => removeBg()} disabled={busy}>
                  {busy ? "去背景中…" : "去除背景"}
                </button>
                <span className="muted small">{progress || (cutUrl ? "已去背景" : "可直接用原图裁剪")}</span>
              </div>
              <div className="form-grid" style={{ marginTop: 14 }}>
                <div>
                  <label>规格</label>
                  <select className="input" value={specId} onChange={(e) => setSpecId(e.target.value)}>
                    {SPECS.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
                  </select>
                </div>
                <div>
                  <label>背景色</label>
                  <select className="input" value={bg} onChange={(e) => setBg(e.target.value)}>
                    {BGS.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
                  </select>
                </div>
                <div>
                  <label>缩放 {zoom.toFixed(2)}×</label>
                  <input type="range" min={0.8} max={2} step={0.02} value={zoom} onChange={(e) => setZoom(Number(e.target.value))} style={{ width: "100%" }} />
                </div>
              </div>
              <label style={{ marginTop: 10 }}>上下位置</label>
              <input type="range" min={-0.3} max={0.3} step={0.01} value={offsetY} onChange={(e) => setOffsetY(Number(e.target.value))} style={{ width: "100%" }} />
              <div className="idphoto-preview-wrap">
                <img
                  ref={(el) => { imgRef.current = el; }}
                  src={srcUrl}
                  alt=""
                  className="idphoto-preview"
                  style={{ width: spec.w, height: spec.h, background: BGS.find((b) => b.id === bg)!.color, objectFit: "cover" }}
                />
              </div>
              <div className="row gap" style={{ marginTop: 14 }}>
                <button className="btn primary" onClick={save}>按规格导出 JPG…</button>
                <span className="muted small">{spec.w} × {spec.h} px</span>
              </div>
            </>
          )}
          {message && <div className="ok-box">{message}</div>}
          {error && <div className="error-box">{error}</div>}
        </div>
        <div className="card note-card">
          <h3>说明</h3>
          <p className="muted">点「去除背景」会下载本地抠图模型（首次需联网），然后选择底色与规格。</p>
          <p className="muted">预览为近似效果，导出会按规格像素重新绘制；可用缩放/上下位置微调。</p>
          <p className="muted">不同机构对头部比例、露耳等有额外要求，请自行确认。</p>
        </div>
      </div>
    </div>
  );
}


function downscale(file: File, maxEdge: number): Promise<File> {
  return createImageBitmap(file).then((bitmap) => {
    const scale = Math.min(1, maxEdge / Math.max(bitmap.width, bitmap.height));
    const w = Math.max(1, Math.round(bitmap.width * scale));
    const h = Math.max(1, Math.round(bitmap.height * scale));
    const canvas = document.createElement("canvas");
    canvas.width = w;
    canvas.height = h;
    canvas.getContext("2d")!.drawImage(bitmap, 0, 0, w, h);
    return new Promise<File>((resolve) => {
      canvas.toBlob((b) => resolve(new File([b!], "photo.jpg", { type: "image/jpeg" })), "image/jpeg", 0.92);
    });
  });
}
