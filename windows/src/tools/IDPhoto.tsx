import { useEffect, useRef, useState } from "react";
import { removeBackground } from "@imgly/background-removal";
import { saveBytes } from "../lib/save";

type Spec = { id: string; group: string; name: string; w: number; h: number };

// 300dpi 换算：px = mm / 25.4 * 300
const px = (mm: number) => Math.round((mm * 300) / 25.4);

const SPECS: Spec[] = [
  // 中国常用证件
  { id: "cn-1", group: "中国常用", name: "一寸 25×35mm", w: 295, h: 413 },
  { id: "cn-s1", group: "中国常用", name: "小一寸 22×32mm", w: 260, h: 378 },
  { id: "cn-b1", group: "中国常用", name: "大一寸 33×48mm", w: 390, h: 567 },
  { id: "cn-2", group: "中国常用", name: "二寸 35×49mm", w: 413, h: 579 },
  { id: "cn-s2", group: "中国常用", name: "小二寸 35×45mm", w: px(35), h: px(45) },
  { id: "cn-id", group: "中国常用", name: "身份证 26×32mm", w: px(26), h: px(32) },
  { id: "cn-passport", group: "中国常用", name: "护照/通行证 33×48mm", w: px(33), h: px(48) },
  { id: "cn-drive", group: "中国常用", name: "驾驶证 22×32mm", w: px(22), h: px(32) },

  // 各国签证 / 护照
  { id: "us-visa", group: "各国签证", name: "美国签证 2×2in（51×51mm）", w: 600, h: 600 },
  { id: "schengen", group: "各国签证", name: "申根签证 35×45mm", w: px(35), h: px(45) },
  { id: "uk", group: "各国签证", name: "英国签证 35×45mm", w: px(35), h: px(45) },
  { id: "ca", group: "各国签证", name: "加拿大签证 50×70mm", w: px(50), h: px(70) },
  { id: "au", group: "各国签证", name: "澳大利亚签证 35×45mm", w: px(35), h: px(45) },
  { id: "nz", group: "各国签证", name: "新西兰签证 35×45mm", w: px(35), h: px(45) },
  { id: "jp-visa", group: "各国签证", name: "日本签证 45×45mm", w: px(45), h: px(45) },
  { id: "kr", group: "各国签证", name: "韩国签证 35×45mm", w: px(35), h: px(45) },
  { id: "sg", group: "各国签证", name: "新加坡签证 35×45mm", w: px(35), h: px(45) },
  { id: "my", group: "各国签证", name: "马来西亚签证 35×50mm", w: px(35), h: px(50) },
  { id: "th", group: "各国签证", name: "泰国签证 40×60mm", w: px(40), h: px(60) },
  { id: "vn", group: "各国签证", name: "越南签证 40×60mm", w: px(40), h: px(60) },
  { id: "in", group: "各国签证", name: "印度签证 51×51mm", w: 600, h: 600 },
  { id: "id", group: "各国签证", name: "印尼签证 30×40mm", w: px(30), h: px(40) },
  { id: "ph", group: "各国签证", name: "菲律宾签证 35×45mm", w: px(35), h: px(45) },
  { id: "br", group: "各国签证", name: "巴西签证 50×70mm", w: px(50), h: px(70) },
  { id: "ru", group: "各国签证", name: "俄罗斯签证 35×45mm", w: px(35), h: px(45) },
  { id: "tr", group: "各国签证", name: "土耳其签证 50×60mm", w: px(50), h: px(60) },
  { id: "ae", group: "各国签证", name: "阿联酋签证 43×55mm", w: px(43), h: px(55) },
  { id: "sa", group: "各国签证", name: "沙特签证 40×60mm", w: px(40), h: px(60) },
  { id: "hk", group: "各国签证", name: "香港护照 40×50mm", w: px(40), h: px(50) },
  { id: "tw", group: "各国签证", name: "台湾 35×45mm", w: px(35), h: px(45) },
  { id: "ie", group: "各国签证", name: "爱尔兰签证 35×45mm", w: px(35), h: px(45) },
  { id: "mx", group: "各国签证", name: "墨西哥签证 32×26mm", w: px(32), h: px(26) },

  // 其他
  { id: "jp-res", group: "其他", name: "日本在留卡 30×40mm", w: px(30), h: px(40) },
  { id: "idp", group: "其他", name: "国际驾照 35×45mm", w: px(35), h: px(45) },
  { id: "resume", group: "其他", name: "简历照 25×35mm", w: 295, h: 413 },
  { id: "degree", group: "其他", name: "毕业证/学位证 33×48mm", w: px(33), h: px(48) },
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
  const [specId, setSpecId] = useState("cn-1");
  const [bg, setBg] = useState("white");
  const [zoom, setZoom] = useState(1.1);
  const [offsetY, setOffsetY] = useState(0);
  const [busy, setBusy] = useState(false);
  const [progress, setProgress] = useState("");
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");
  const imgRef = useRef<HTMLImageElement | null>(null);
  const fileRef = useRef<File | null>(null);
  const [camOpen, setCamOpen] = useState(false);
  const [camErr, setCamErr] = useState("");
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const streamRef = useRef<MediaStream | null>(null);

  // 打开相机：取前置摄像头预览，关闭时释放
  useEffect(() => {
    if (!camOpen) return;
    let cancelled = false;
    setCamErr("");
    navigator.mediaDevices
      .getUserMedia({ video: { facingMode: "user", width: { ideal: 1280 }, height: { ideal: 960 } }, audio: false })
      .then((stream) => {
        if (cancelled) {
          stream.getTracks().forEach((t) => t.stop());
          return;
        }
        streamRef.current = stream;
        if (videoRef.current) videoRef.current.srcObject = stream;
      })
      .catch((e) => setCamErr(String(e?.message ?? e)));
    return () => {
      cancelled = true;
      streamRef.current?.getTracks().forEach((t) => t.stop());
      streamRef.current = null;
    };
  }, [camOpen]);

  const shoot = () => {
    const v = videoRef.current;
    if (!v || !v.videoWidth) {
      setCamErr("相机还没准备好，请稍候再按快门");
      return;
    }
    const canvas = document.createElement("canvas");
    canvas.width = v.videoWidth;
    canvas.height = v.videoHeight;
    canvas.getContext("2d")!.drawImage(v, 0, 0, canvas.width, canvas.height);
    canvas.toBlob((blob) => {
      if (!blob) return;
      pick(new File([blob], "camera.jpg", { type: "image/jpeg" }));
      setCamOpen(false);
    }, "image/jpeg", 0.94);
  };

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
          <button className="btn idphoto-cam-btn" onClick={() => setCamOpen(true)}>📷 用相机拍摄（带头部取景框）</button>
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
                    {Array.from(new Set(SPECS.map((s) => s.group))).map((g) => (
                      <optgroup key={g} label={g}>
                        {SPECS.filter((s) => s.group === g).map((s) => (
                          <option key={s.id} value={s.id}>{s.name}</option>
                        ))}
                      </optgroup>
                    ))}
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
          <p className="muted">「用相机拍摄」会打开前置摄像头，把头部放进取景框中央后按快门即可。</p>
          <p className="muted">点「去除背景」会下载本地抠图模型（首次需联网），然后选择底色与规格。</p>
          <p className="muted">预览为近似效果，导出会按规格像素重新绘制；可用缩放/上下位置微调。</p>
          <p className="muted">规格按各国常见要求（300dpi 换算），实际以使领馆或办证机构的最新要求为准；头部比例、露耳、底色等细节请自行核对。</p>
        </div>
      </div>
      {camOpen && (
        <div className="idphoto-cam">
          <video ref={videoRef} className="idphoto-cam-video" autoPlay playsInline muted />
          <div className="idphoto-cam-wrap" aria-hidden="true">
            <svg viewBox="0 0 300 380">
              <path
                d="M26 356 C 26 292 70 232 120 204 A 60 74 0 1 1 180 204 C 230 232 274 292 274 356"
                fill="none"
                stroke="rgba(255,255,255,.95)"
                strokeWidth="2.6"
                strokeLinecap="round"
                strokeLinejoin="round"
              />
            </svg>
            <span>头部居中、肩膀放入框内</span>
          </div>
          <button className="idphoto-cam-cancel" onClick={() => setCamOpen(false)}>取消</button>
          <div className="idphoto-cam-bottom">
            <button className="idphoto-cam-shutter" onClick={shoot} aria-label="拍照" />
            <span className="idphoto-cam-tip">正对镜头 · 光线充足</span>
          </div>
          {camErr && <div className="idphoto-cam-err">相机不可用：{camErr}</div>}
        </div>
      )}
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
