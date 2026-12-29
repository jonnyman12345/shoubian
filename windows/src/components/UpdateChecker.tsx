import { useEffect, useRef, useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { isAndroid } from "../lib/platform";

type AppUpdate = { version: string; url: string; filename: string };

export default function UpdateChecker() {
  const [info, setInfo] = useState<AppUpdate | null>(null);
  const [state, setState] = useState<"idle" | "checking" | "latest" | "available" | "downloading" | "done" | "error">("idle");
  const [message, setMessage] = useState("");
  const [dismissed, setDismissed] = useState(false);
  const started = useRef(false);

  const check = async () => {
    setState("checking");
    setMessage("");
    try {
      const upd = await invoke<AppUpdate | null>("check_app_update");
      if (upd) {
        setInfo(upd);
        setState("available");
      } else {
        setInfo(null);
        setState("latest");
      }
    } catch {
      setState("error");
    }
  };

  useEffect(() => {
    if (started.current) return;
    started.current = true;
    check();
  }, []);

  const install = async () => {
    if (!info) return;
    setState("downloading");
    setMessage(`正在下载 ${info.filename}…`);
    try {
      const path = await invoke<string>("download_update", { url: info.url, filename: info.filename });
      setMessage("下载完成，正在打开安装…");
      const msg = await invoke<string>("install_update", { path });
      setState("done");
      setMessage(
        isAndroid
          ? `${msg}。若提示“禁止安装未知应用”，请在系统弹窗里允许手边安装，然后返回再点一次。`
          : msg
      );
    } catch (e: any) {
      setState("error");
      setMessage(String(e?.message ?? e));
    }
  };

  const visible = !dismissed && !!info && (state === "available" || state === "downloading" || state === "done" || state === "error");
  if (!visible || !info) return null;

  return (
    <div className="update-backdrop">
      <div className="update-modal">
        <div className="update-icon">↑</div>
        <div className="update-title">发现新版本 v{info.version}</div>
        <div className="update-desc">
          {state === "available" && "启动时自动检测到更新；安装包会从国内镜像下载。"}
          {state === "downloading" && message}
          {state === "done" && message}
          {state === "error" && (
            <span className="update-error">{message || "更新失败，请检查网络后重试。"}</span>
          )}
        </div>
        {state === "available" && (
          <div className="update-actions">
            <button className="btn ghost" onClick={() => setDismissed(true)}>稍后</button>
            <button className="btn primary" onClick={install}>立即更新</button>
          </div>
        )}
        {state === "downloading" && (
          <div className="update-actions">
            <span className="muted small">请保持应用打开</span>
          </div>
        )}
        {state === "done" && (
          <div className="update-actions">
            <button className="btn primary" onClick={() => setDismissed(true)}>知道了</button>
          </div>
        )}
        {state === "error" && (
          <div className="update-actions">
            <button className="btn ghost" onClick={() => setDismissed(true)}>关闭</button>
            <button className="btn primary" onClick={install}>重试</button>
          </div>
        )}
      </div>
    </div>
  );
}
