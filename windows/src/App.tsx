import { useState } from "react";
import { isAndroid } from "./lib/platform";
import { TOOLS, ToolId } from "./toolMeta";
import { renderTool } from "./toolRegistry";
import MobileApp from "./MobileApp";
import UpdateChecker from "./components/UpdateChecker";
import AboutModal from "./components/AboutModal";

export default function App() {
  if (isAndroid) return <MobileApp />;
  return <DesktopApp />;
}

function DesktopApp() {
  const [tool, setTool] = useState<ToolId | "home">("home");
  const [showAbout, setShowAbout] = useState(false);

  return (
    <div className="app-shell">
      <aside className="sidebar">
        <div className="brand">
          <div className="brand-logo">手</div>
          <div>
            <div className="brand-name">手边</div>
            <div className="brand-sub">常用工具合集</div>
          </div>
        </div>
        <div className="side-label">工具</div>
        <nav className="nav">
          <button className={"nav-item" + (tool === "home" ? " active" : "")} onClick={() => setTool("home")}>
            <span className="nav-icon">⌂</span> 全部工具
          </button>
          {TOOLS.map((t) => (
            <button
              key={t.id}
              className={"nav-item" + (tool === t.id ? " active" : "")}
              onClick={() => setTool(t.id)}
            >
              <span className="nav-icon" style={{ background: t.color }}>{t.icon}</span> {t.name}
            </button>
          ))}
        </nav>
        <div className="side-footer">
          <div>手边 Windows 版 0.6.25</div>
          <button className="about-link" onClick={() => setShowAbout(true)}>关于软件</button>
          <div className="side-muted">文件只在本机处理</div>
        </div>
      </aside>
      <main className="main">
        {tool === "home" ? <Home onOpen={setTool} onAbout={() => setShowAbout(true)} /> : renderTool(tool)}
      </main>
      <UpdateChecker />
      <AboutModal open={showAbout} onClose={() => setShowAbout(false)} />
    </div>
  );
}

function Home({ onOpen, onAbout }: { onOpen: (id: ToolId) => void; onAbout: () => void }) {
  const groups = Array.from(new Set(TOOLS.map((t) => t.group)));
  return (
    <div className="tool-page home-page">
      <div className="home-head">
        <div>
          <h1>全部工具</h1>
          <p>常用的小工具，打开即用，文件只在本机处理</p>
        </div>
        <div className="home-head-actions">
          <button className="about-pill" onClick={onAbout}>
            <span className="about-pill-icon">i</span>
            关于软件
          </button>
        </div>
      </div>
      {groups.map((g) => (
        <section key={g} className="home-group">
          <h2 className="group-title">{g}</h2>
          <div className="card-grid">
            {TOOLS.filter((t) => t.group === g).map((t) => (
              <button key={t.id} className="tool-card" onClick={() => onOpen(t.id)}>
                <span className="tool-icon" style={{ background: t.color }}>{t.icon}</span>
                <span className="tool-text">
                  <span className="tool-name">{t.name}</span>
                  <span className="tool-desc">{t.desc}</span>
                </span>
                <span className="tool-arrow">›</span>
              </button>
            ))}
          </div>
        </section>
      ))}
      <div className="home-note">
        Windows 版 23 个工具已全部就位：视频快剪也补齐了去停顿、字幕烧录、文字水印和审片。
      </div>
    </div>
  );
}
