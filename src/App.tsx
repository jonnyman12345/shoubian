import { useState } from "react";
import Calculator from "./tools/Calculator";
import Calendar from "./tools/Calendar";
import Currency from "./tools/Currency";
import QrCodeTool from "./tools/QrCodeTool";
import MergePdf from "./tools/MergePdf";
import ImagesToPdf from "./tools/ImagesToPdf";
import Rename from "./tools/Rename";
import PdfTools from "./tools/PdfTools";
import Archive from "./tools/Archive";
import ImageConvert from "./tools/ImageConvert";
import MarkdownEditor from "./tools/MarkdownEditor";
import Health from "./tools/Health";
import Parcel from "./tools/Parcel";
import VideoDownload from "./tools/VideoDownload";
import VideoCut from "./tools/VideoCut";
import Ocr from "./tools/Ocr";
import SystemInfoView from "./tools/SystemInfo";
import SystemOptimize from "./tools/SystemOptimize";

type ToolId =
  | "home"
  | "calculator"
  | "calendar"
  | "currency"
  | "qr"
  | "mergePdf"
  | "pdfTools"
  | "imagesToPdf"
  | "imageConvert"
  | "archive"
  | "markdown"
  | "rename"
  | "health"
  | "parcel"
  | "videoDownload"
  | "videoCut"
  | "ocr"
  | "systemInfo"
  | "systemOptimize";

const TOOLS: { id: ToolId; name: string; desc: string; icon: string; color: string; group: string }[] = [
  { id: "calculator", name: "计算器", desc: "四则运算 · 括号 · 百分比", icon: "＋", color: "#2563EB", group: "日常" },
  { id: "calendar", name: "日历", desc: "公历 · 农历 · 节气", icon: "日", color: "#DC2626", group: "日常" },
  { id: "currency", name: "货币换算", desc: "实时汇率 · 离线缓存", icon: "$", color: "#CA8A04", group: "日常" },
  { id: "qr", name: "二维码", desc: "文字/链接生成二维码 PNG", icon: "▦", color: "#0D9488", group: "日常" },
  { id: "mergePdf", name: "合并 PDF", desc: "多个 PDF 排序合并", icon: "P", color: "#7C3AED", group: "文件" },
  { id: "pdfTools", name: "PDF 工具", desc: "提取 · 删除 · 旋转页面", icon: "页", color: "#6D28D9", group: "文件" },
  { id: "imagesToPdf", name: "图片转 PDF", desc: "JPG / PNG 每张一页", icon: "图", color: "#059669", group: "文件" },
  { id: "imageConvert", name: "图片压缩转换", desc: "缩放 · JPG/PNG/WebP", icon: "缩", color: "#0891B2", group: "文件" },
  { id: "archive", name: "压缩解压", desc: "ZIP 压缩与解压", icon: "压", color: "#B45309", group: "文件" },
  { id: "rename", name: "批量重命名", desc: "查找替换 · 统一前缀", icon: "名", color: "#4F46E5", group: "文件" },
  { id: "markdown", name: "MD 文档编辑器", desc: "Markdown 实时预览 · 导出 HTML", icon: "M", color: "#3B5BDB", group: "文档" },
  { id: "health", name: "健康小助手", desc: "医学问答 · 接口可配置", icon: "医", color: "#D81B60", group: "网络" },
  { id: "parcel", name: "快递查询", desc: "单号自动识别 · 物流轨迹", icon: "递", color: "#EA580C", group: "网络" },
  { id: "videoDownload", name: "视频下载", desc: "yt-dlp · 链接/分享文本", icon: "↓", color: "#9333EA", group: "网络" },
  { id: "videoCut", name: "视频快剪", desc: "转码 · 压缩 · 截取 · 提取音频", icon: "剪", color: "#7C3AED", group: "视频" },
  { id: "ocr", name: "OCR 识字", desc: "图片/截图识别中文英文", icon: "识", color: "#0891B2", group: "文件" },
  { id: "systemInfo", name: "系统信息", desc: "CPU · 内存 · 磁盘", icon: "系", color: "#0F766E", group: "系统" },
  { id: "systemOptimize", name: "系统优化", desc: "扫描缓存 · 移入隔离区", icon: "优", color: "#B45309", group: "系统" },
];

export default function App() {
  const [tool, setTool] = useState<ToolId>("home");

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
          <div>手边 Windows 版 0.4.0</div>
          <div className="side-muted">文件只在本机处理</div>
        </div>
      </aside>
      <main className="main">
        {tool === "home" && <Home onOpen={setTool} />}
        {tool === "calculator" && <Calculator />}
        {tool === "calendar" && <Calendar />}
        {tool === "currency" && <Currency />}
        {tool === "qr" && <QrCodeTool />}
        {tool === "mergePdf" && <MergePdf />}
        {tool === "pdfTools" && <PdfTools />}
        {tool === "imagesToPdf" && <ImagesToPdf />}
        {tool === "imageConvert" && <ImageConvert />}
        {tool === "archive" && <Archive />}
        {tool === "markdown" && <MarkdownEditor />}
        {tool === "rename" && <Rename />}
        {tool === "health" && <Health />}
        {tool === "parcel" && <Parcel />}
        {tool === "videoDownload" && <VideoDownload />}
        {tool === "videoCut" && <VideoCut />}
        {tool === "ocr" && <Ocr />}
        {tool === "systemInfo" && <SystemInfoView />}
        {tool === "systemOptimize" && <SystemOptimize />}
      </main>
    </div>
  );
}

function Home({ onOpen }: { onOpen: (id: ToolId) => void }) {
  const groups = Array.from(new Set(TOOLS.map((t) => t.group)));
  return (
    <div className="tool-page home-page">
      <div className="home-head">
        <div>
          <h1>全部工具</h1>
          <p>常用的小工具，打开即用，文件只在本机处理</p>
        </div>
        <div className="platform-badge">Windows</div>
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
        这是 Windows 版的第四批工具：新增视频快剪（基础）、OCR 识字、系统信息、系统优化。后续版本会继续加入证件照、OFD、会议纪要、电子书和屏幕取色。
      </div>
    </div>
  );
}
