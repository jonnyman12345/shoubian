import { useEffect, useMemo, useRef, useState } from "react";
import { getVersion } from "@tauri-apps/api/app";
import { TOOLS, ToolId, ToolMeta } from "./toolMeta";
import { renderTool } from "./toolRegistry";
import ToolIcon from "./components/ToolIcon";
import AboutModal from "./components/AboutModal";
import UpdateChecker from "./components/UpdateChecker";
import Health from "./tools/Health";
import { setLang, t as tr, useLang } from "./i18n";

type Tab = "tools" | "health" | "mine";

const QUICK_IDS: ToolId[] = ["calculator", "calendar", "parcel", "qr"];
const FILE_IDS: ToolId[] = ["ofd", "mergePdf", "pdfTools", "imagesToPdf"];
const MORE_IDS: ToolId[] = ["meeting", "idPhoto", "markdown", "currency", "wifi"];

function interfaceHost() {
  try {
    const raw = localStorage.getItem("shoubian.health.config");
    if (!raw) return "166.88.99.160";
    const cfg = JSON.parse(raw);
    const url = new URL(cfg.baseUrl || "http://166.88.99.160:3065/v1");
    return url.host;
  } catch {
    return "166.88.99.160";
  }
}

export default function MobileApp() {
  const lang = useLang();
  const [tab, setTab] = useState<Tab>("tools");
  const [tool, setTool] = useState<ToolId | "home">("home");
  const [q, setQ] = useState("");
  const [about, setAbout] = useState(false);
  const [version, setVersion] = useState("0.6.33");
  const scrollRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    getVersion().then((v) => v && setVersion(v)).catch(() => {});
  }, []);

  // 切换 Tab / 打开工具时回到顶部
  useEffect(() => {
    if (scrollRef.current) scrollRef.current.scrollTop = 0;
  }, [tab, tool]);

  const qq = q.trim().toLowerCase();
  const searchResults = qq
    ? TOOLS.filter((t) => (t.name + t.desc).toLowerCase().includes(qq))
    : [];

  const pick = (ids: ToolId[]) =>
    ids
      .map((id) => TOOLS.find((t) => t.id === id))
      .filter((t): t is ToolMeta => !!t);
  const quickTools = pick(QUICK_IDS);
  const fileTools = pick(FILE_IDS);
  const moreTools = pick(MORE_IDS);
  const ocr = TOOLS.find((t) => t.id === "ocr");

  const openTool = (id: ToolId) => {
    if (id === "health") {
      setTab("health");
      setTool("home");
      return;
    }
    setTool(id);
  };

  const switchTab = (t: Tab) => {
    setTool("home");
    setTab(t);
  };

  const current = tool !== "home" ? TOOLS.find((t) => t.id === tool) : undefined;
  const host = useMemo(() => interfaceHost(), [tab]);

  return (
    <div className={"m-app" + (tool !== "home" ? " m-detail" : "")}>
      {tool !== "home" ? (
        <>
          <div className="m-topbar">
            <button className="m-back" onClick={() => setTool("home")} aria-label="返回">
              <svg viewBox="0 0 24 24">
                <path d="M15 5l-7 7 7 7" />
              </svg>
            </button>
            <strong>{current ? tr(current.name) : ""}</strong>
            <span className="m-topbar-pad" />
          </div>
          <div className="m-scroll m-scroll-tool" ref={scrollRef}>{renderTool(tool)}</div>
        </>
      ) : (
        <>
          <div className="m-scroll" ref={scrollRef}>
            {tab === "tools" && (
              <>
                <header className="m-head">
                  <div className="m-brand">
                    <span className="m-logo">{lang === "en" ? "S" : "手"}</span>
                    <span className="m-brand-t">
                      <strong>{lang === "en" ? "Shoubian" : "手边"}</strong>
                      <em>{tr("常用工具 · 文件只在本机处理")}</em>
                    </span>
                  </div>
                  <button className="m-pill" onClick={() => setAbout(true)}>
                    {tr("关于")}
                  </button>
                </header>

                <div className="m-search">
                  <span className="m-search-ico">
                    <svg viewBox="0 0 24 24">
                      <circle cx="11" cy="11" r="6.5" />
                      <path d="M16 16l4.5 4.5" />
                    </svg>
                  </span>
                  <input
                    value={q}
                    onChange={(e) => setQ(e.target.value)}
                    placeholder={tr("搜索工具：PDF、证件照、快递…")}
                    aria-label={tr("搜索工具：PDF、证件照、快递…")}
                  />
                </div>

                {qq ? (
                  <>
                    <div className="m-grid">
                      {searchResults.map((t) => (
                        <button key={t.id} className="m-card" onClick={() => openTool(t.id)}>
                          <span className="m-card-top">
                            <ToolIcon id={t.id} />
                            <span className="m-card-arrow">›</span>
                          </span>
                          <span className="m-card-name">{tr(t.name)}</span>
                          <span className="m-card-desc">{tr(t.desc)}</span>
                        </button>
                      ))}
                    </div>
                    {searchResults.length === 0 && (
                      <p className="m-empty">{tr("没有找到相关工具，换个词试试。")}</p>
                    )}
                  </>
                ) : (
                  <>
                    <button className="m-hero" onClick={() => openTool("health")}>
                      <span className="m-hero-kicker">{tr("AI · 医学问答")}</span>
                      <strong>{tr("健康小助手")}</strong>
                      <em>{tr("上传体检报告 / 化验单，直接问")}</em>
                      <span className="m-hero-btn">{tr("问一问 →")}</span>
                    </button>

                    <div className="m-sec"><span>{tr("常用")}</span></div>
                    <div className="m-quick">
                      {quickTools.map((t) => (
                        <button key={t.id} className="m-q" onClick={() => openTool(t.id)}>
                          <ToolIcon id={t.id} className="sm" />
                          <span>{tr(t.name)}</span>
                        </button>
                      ))}
                    </div>

                    <div className="m-sec"><span>{tr("文件工具")}</span></div>
                    <div className="m-files">
                      {fileTools.map((t) => (
                        <button
                          key={t.id}
                          className={"m-f" + (t.id === "ofd" ? " hl" : "")}
                          onClick={() => openTool(t.id)}
                        >
                          <ToolIcon id={t.id} />
                          <span className="m-f-name">{tr(t.name)}</span>
                          <span className="m-f-desc">{tr(t.desc)}</span>
                        </button>
                      ))}
                      {ocr && (
                        <button className="m-f wide" onClick={() => openTool("ocr")}>
                          <ToolIcon id="ocr" />
                          <span className="m-f-txt">
                            <span className="m-f-name">{tr(ocr.name)}</span>
                            <span className="m-f-desc">{tr(ocr.desc)}</span>
                          </span>
                          <span className="m-card-arrow">›</span>
                        </button>
                      )}
                    </div>

                    <div className="m-sec"><span>{tr("更多")}</span></div>
                    <div className="m-more">
                      {moreTools.map((t) => (
                        <button key={t.id} className="m-m" onClick={() => openTool(t.id)}>
                          <ToolIcon id={t.id} className="sm" />
                          <span>{tr(t.name)}</span>
                        </button>
                      ))}
                    </div>
                  </>
                )}

                <p className="m-foot">{lang === "en" ? `Shoubian for Android ${version} · files are saved to Downloads` : `Android 版 ${version} · 文件保存在手机「下载」目录`}</p>
              </>
            )}

            {tab === "health" && <Health />}

            {tab === "mine" && (
              <>
                <header className="m-head">
                  <div className="m-brand">
                    <span className="m-logo">{lang === "en" ? "S" : "手"}</span>
                    <span className="m-brand-t">
                      <strong>{tr("我的")}</strong>
                      <em>{tr("设置与软件信息")}</em>
                    </span>
                  </div>
                </header>

                <div className="m-ucard">
                  <div>
                    <span className="m-uc-title">{tr("手边 Android 版")}</span>
                    <span className="m-uc-ver">{version} · arm64</span>
                  </div>
                  <span className="m-tag">{tr("自动检查")}</span>
                </div>

                <div className="m-list">
                  <button
                    className="m-row"
                    onClick={() => window.dispatchEvent(new Event("shoubian-check-update"))}
                  >
                    <span className="m-ri">
                      <svg viewBox="0 0 24 24">
                        <path d="M12 4v10" />
                        <path d="M8 10l4 4 4-4" />
                        <path d="M5 19h14" />
                      </svg>
                    </span>
                    <span className="m-rl">{tr("检查更新")}</span>
                    <span className="m-rv">{tr("自动")}</span>
                    <span className="m-chev">›</span>
                  </button>
                  <button className="m-row" onClick={() => setAbout(true)}>
                    <span className="m-ri">
                      <svg viewBox="0 0 24 24">
                        <circle cx="12" cy="12" r="8" />
                        <path d="M12 11v5" />
                        <path d="M12 7.6v.2" />
                      </svg>
                    </span>
                    <span className="m-rl">{tr("关于")}</span>
                    <span className="m-chev">›</span>
                  </button>
                  <button className="m-row" onClick={() => switchTab("health")}>
                    <span className="m-ri">
                      <svg viewBox="0 0 24 24">
                        <path d="M7 3h7l4 4v14H7z" />
                        <path d="M14 3v4h4" />
                        <path d="M10 12h5M10 16h5" />
                      </svg>
                    </span>
                    <span className="m-rl">{tr("健康小助手接口")}</span>
                    <span className="m-rv">{host}</span>
                    <span className="m-chev">›</span>
                  </button>
                  <button className="m-row" onClick={() => setLang(lang === "zh" ? "en" : "zh")}>
                    <span className="m-ri">
                      <svg viewBox="0 0 24 24">
                        <circle cx="12" cy="12" r="8" />
                        <path d="M4 12h16M12 4c2.5 2.4 2.5 13.6 0 16M12 4c-2.5 2.4-2.5 13.6 0 16" />
                      </svg>
                    </span>
                    <span className="m-rl">{tr("语言")}</span>
                    <span className="m-rv">{lang === "en" ? "English" : "中文"}</span>
                    <span className="m-chev">›</span>
                  </button>
                  <div className="m-row static">
                    <span className="m-ri">
                      <svg viewBox="0 0 24 24">
                        <path d="M4 8l8-4 8 4v8l-8 4-8-4z" />
                        <path d="M4 8l8 4 8-4" />
                        <path d="M12 12v8" />
                      </svg>
                    </span>
                    <span className="m-rl">{tr("文件保存位置")}</span>
                    <span className="m-rv">Download</span>
                  </div>
                </div>

                <p className="m-foot">{tr("文件只在本机处理，不上传服务器。")}</p>
              </>
            )}
          </div>

          <nav className="m-tabbar">
            <button className={"m-tab" + (tab === "tools" ? " active" : "")} onClick={() => switchTab("tools")}>
              <svg viewBox="0 0 24 24">
                <rect x="4" y="4" width="7" height="7" rx="2" />
                <rect x="13" y="4" width="7" height="7" rx="2" />
                <rect x="4" y="13" width="7" height="7" rx="2" />
                <rect x="13" y="13" width="7" height="7" rx="2" />
              </svg>
              <span>{tr("工具")}</span>
            </button>
            <button
              className={"m-tab" + (tab === "health" ? " active" : "")}
              onClick={() => switchTab("health")}
            >
              <svg viewBox="0 0 24 24">
                <path d="M20 11.5a7.5 7.5 0 0 1-10.9 6.6L4 19.5l1.5-4.5A7.5 7.5 0 1 1 20 11.5z" />
                <path d="M9 11h6M12 8v6" />
              </svg>
              <span>{tr("健康")}</span>
            </button>
            <button className={"m-tab" + (tab === "mine" ? " active" : "")} onClick={() => switchTab("mine")}>
              <svg viewBox="0 0 24 24">
                <circle cx="12" cy="8.5" r="3.6" />
                <path d="M5 20c1-3.6 3.8-5.4 7-5.4S18 16.4 19 20" />
              </svg>
              <span>{tr("我的")}</span>
            </button>
          </nav>
        </>
      )}

      <UpdateChecker />
      <AboutModal open={about} onClose={() => setAbout(false)} />
    </div>
  );
}
