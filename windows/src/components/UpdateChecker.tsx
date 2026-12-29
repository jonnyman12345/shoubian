import { useEffect, useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { isAndroid } from "../lib/platform";

type AppUpdate = { version: string; url: string; filename: string };

export default function UpdateChecker() {
  const [info, setInfo] = useState<AppUpdate | null>(null);
  const [state, setState] = useState<"idle" | "checking" | "latest" | "available" | "downloading" | "done" | "error">("idle");
  const [message, setMessage] = useState("");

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
    } catch (e: any) {
      setState("error");
      setMessage(String(e?.message ?? e));
    }
  };

  useEffect(() => {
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

  return (
    <div className="update-bar">
      {state === "checking" && <span className="muted small">正在检查更新…</span>}
      {state === "latest" && (
        <span className="muted small">
          已是最新版本 <button className="link-btn" onClick={check}>重新检查</button>
        </span>
      )}
      {state === "available" && info && (
        <>
          <span className="update-text">发现新版本 <b>v{info.version}</b></span>
          <button className="btn primary" onClick={install}>下载并更新</button>
        </>
      )}
      {state === "downloading" && <span className="muted small">{message}</span>}
      {(state === "done" || state === "error") && (
        <span className={state === "error" ? "update-error" : "update-ok"}>
          {message}
          {state === "error" && <button className="link-btn" onClick={check}>重试</button>}
        </span>
      )}
      {state === "idle" && <button className="link-btn" onClick={check}>检查更新</button>}
    </div>
  );
}
