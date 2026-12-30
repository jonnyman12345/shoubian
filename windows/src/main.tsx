import React from "react";
import ReactDOM from "react-dom/client";
import App from "./App";
import "./styles.css";
import "./mobile.css";

// Android edge-to-edge：MainActivity 通过 __sbInsets 暴露系统栏高度（CSS px）
function applySystemInsets() {
  const bridge = (window as any).__sbInsets;
  if (!bridge) return;
  const root = document.documentElement;
  try {
    const top = Number(bridge.top()) || 0;
    const bottom = Number(bridge.bottom()) || 0;
    if (top > 0) root.style.setProperty("--sb-top", top.toFixed(1) + "px");
    if (bottom > 0) root.style.setProperty("--sb-bottom", bottom.toFixed(1) + "px");
  } catch {
    /* 忽略 */
  }
}
applySystemInsets();
window.addEventListener("resize", applySystemInsets);
setInterval(applySystemInsets, 800);

ReactDOM.createRoot(document.getElementById("root")!).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>
);
