import { useEffect, useRef, useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { listen } from "@tauri-apps/api/event";
import { getVersion } from "@tauri-apps/api/app";
import { isAndroid } from "../lib/platform";

type AppUpdate = { version: string; url: string; filename: string };
type Progress = { downloaded: number; total: number; percent: number };

function mb(n: number) {
  return (n / 1024 / 1024).toFixed(1);
}

export default function UpdateChecker() {
  const [info, setInfo] = useState<AppUpdate | null>(null);
  const [state, setState] = useState<"idle" | "checking" | "latest" | "available" | "downloading" | "done" | "error">("idle");
  const [message, setMessage] = useState("");
  const [dismissed, setDismissed] = useState(false);
  const [manual, setManual] = useState(false);
  const [progress, setProgress] = useState<Progress | null>(null);
  const [currentVersion, setCurrentVersion] = useState("");
  const started = useRef(false);

  const check = async (isManual = false) => {
    setManual(isManual);
    setDismissed(false);
    setState("checking");
    setMessage("");
    setProgress(null);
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
      setMessage(typeof e === "string" ? e : String(e?.message ?? "检查更新失败"));
    }
  };

  useEffect(() => {
    getVersion().then(setCurrentVersion).catch(() => {});
    const onManual = () => check(true);
    window.addEventListener("shoubian-check-update", onManual);
    if (!started.current) {
      started.current = true;
      check(false);
    }
    return () => window.removeEventListener("shoubian-check-update", onManual);
  }, []);

  const install = async () => {
    if (!info) return;
    setState("downloading");
    setMessage(`正在下载 ${info.filename}…`);
    setProgress({ downloaded: 0, total: 0, percent: 0 });
    const unlisten = await listen<Progress>("update-download-progress", (event) => {
      setProgress(event.payload);
    });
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
      setMessage(typeof e === "string" ? e : String(e?.message ?? e));
    } finally {
      unlisten();
    }
  };

  const visible =
    !dismissed &&
    (state === "available" ||
      state === "downloading" ||
      state === "done" ||
      (state === "error" && (manual || !!info)) ||
      (manual && (state === "checking" || state === "latest" || state === "error")));

  if (!visible) return null;

  const title =
    state === "checking"
      ? "正在检查更新…"
      : state === "latest"
      ? "已是最新版本"
      : state === "available" && info
      ? `发现新版本 v${info.version}`
      : state === "downloading"
      ? "正在下载更新"
      : state === "done"
      ? "更新已开始安装"
      : "检查更新失败";

  return (
    <div className="update-backdrop">
      <div className="update-modal">
        <div className="update-icon">{state === "latest" ? "✓" : "↑"}</div>
        <div className="update-title">{title}</div>
        <div className="update-desc">
          {state === "checking" && "正在连接更新服务器，请稍候…"}
          {state === "latest" && `当前已是最新版本${currentVersion ? ` v${currentVersion}` : ""}，无需更新。`}
          {state === "available" && "启动时自动检测到更新；安装包会从国内镜像下载。"}
          {state === "done" && message}
          {state === "error" && (
            <span className="update-error">{message || "更新失败，请检查网络后重试。"}</span>
          )}
        </div>
        {state === "downloading" && progress && (
          <div className="update-progress-wrap">
            <div className="update-progress">
              <div
                className="update-progress-fill"
                style={{ width: `${Math.max(0, Math.min(100, progress.percent || 0))}%` }}
              />
            </div>
            <div className="update-progress-text">
              {progress.total > 0
                ? `${Math.round(progress.percent)}% · ${mb(progress.downloaded)} / ${mb(progress.total)} MB`
                : `已下载 ${mb(progress.downloaded)} MB`}
            </div>
            <div className="muted small">请保持应用打开</div>
          </div>
        )}
        {state === "available" && (
          <div className="update-actions">
            <button
              className="btn ghost"
              onClick={() => {
                setDismissed(true);
                setManual(false);
              }}
            >
              稍后
            </button>
            <button className="btn primary" onClick={install}>立即更新</button>
          </div>
        )}
        {state === "latest" && (
          <div className="update-actions">
            <button className="btn primary" onClick={() => { setDismissed(true); setManual(false); }}>关闭</button>
          </div>
        )}
        {state === "done" && (
          <div className="update-actions">
            <button className="btn primary" onClick={() => { setDismissed(true); setManual(false); }}>知道了</button>
          </div>
        )}
        {state === "error" && (
          <div className="update-actions">
            <button className="btn ghost" onClick={() => { setDismissed(true); setManual(false); }}>关闭</button>
            <button className="btn primary" onClick={() => (info ? install() : check(true))}>重试</button>
          </div>
        )}
      </div>
    </div>
  );
}
