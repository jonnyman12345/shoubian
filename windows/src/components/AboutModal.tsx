import { useEffect, useState } from "react";
import { getVersion } from "@tauri-apps/api/app";
import { isAndroid } from "../lib/platform";

export default function AboutModal({ open, onClose }: { open: boolean; onClose: () => void }) {
  const [version, setVersion] = useState("");
  useEffect(() => {
    if (open) getVersion().then(setVersion).catch(() => {});
  }, [open]);

  if (!open) return null;

  const checkUpdate = () => {
    onClose();
    window.dispatchEvent(new CustomEvent("shoubian-check-update"));
  };

  return (
    <div className="update-backdrop" onClick={onClose}>
      <div className="update-modal about-modal" onClick={(e) => e.stopPropagation()}>
        <div className="about-logo">手</div>
        <div className="update-title">手边</div>
        <div className="about-version">
          {isAndroid ? "Android 版" : "Windows 版"} {version ? `v${version}` : ""}
        </div>
        <div className="about-desc">
          常用工具合集。文件只在本机处理，视频/PDF/图片/文档等常用小工具打开即用。
        </div>
        <div className="about-rows">
          <div><span>软件名称</span><b>手边</b></div>
          <div><span>当前版本</span><b>{version ? `v${version}` : "读取中…"}</b></div>
          <div><span>运行平台</span><b>{isAndroid ? "Android（arm64）" : "Windows（x64）"}</b></div>
          <div><span>更新方式</span><b>启动自动检测 + 手动检查</b></div>
        </div>
        <div className="update-actions">
          <button className="btn ghost" onClick={onClose}>关闭</button>
          <button className="btn primary" onClick={checkUpdate}>检查更新</button>
        </div>
      </div>
    </div>
  );
}
