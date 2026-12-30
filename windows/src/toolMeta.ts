import { isAndroid } from "./lib/platform";

export type ToolId =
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
  | "systemOptimize"
  | "idPhoto"
  | "ofd"
  | "meeting"
  | "ebook"
  | "screenColor"
  | "wifi";

export type ToolMeta = { id: ToolId; name: string; desc: string; icon: string; color: string; group: string };

export const TOOLS_ALL: ToolMeta[] = [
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
  { id: "idPhoto", name: "证件照", desc: "抠图 · 底色 · 规格裁剪", icon: "照", color: "#7C5CFF", group: "图像" },
  { id: "screenColor", name: "屏幕取色", desc: "截屏/图片点击取色", icon: "色", color: "#DB2777", group: "图像" },
  { id: "ofd", name: "OFD 转换", desc: "OFD 转 PDF", icon: "O", color: "#0E7490", group: "文件" },
  { id: "meeting", name: "会议纪要", desc: "录音/音频转写 · Markdown", icon: "会", color: "#BE185D", group: "文档" },
  { id: "ebook", name: "电子书", desc: "Z-Library 搜索下载", icon: "书", color: "#4338CA", group: "网络" },
  { id: "wifi", name: "Wi-Fi 排查", desc: "延迟尖峰 · 信道干扰 · DNS/VPN", icon: "信", color: "#0EA5E9", group: "网络" },
];

const MOBILE_IDS = new Set<ToolId>([
  "calculator", "calendar", "currency", "qr",
  "mergePdf", "pdfTools", "imagesToPdf",
  "markdown", "ocr", "health", "parcel", "meeting", "idPhoto", "ofd", "wifi",
]);

export const TOOLS = isAndroid ? TOOLS_ALL.filter((t) => MOBILE_IDS.has(t.id)) : TOOLS_ALL;

/** Android 版首页的三段分组（与桌面分组不同，按界面改版方案整理） */
export const MOBILE_GROUPS: { title: string; ids: ToolId[] }[] = [
  { title: "日常", ids: ["calculator", "calendar", "currency", "qr"] },
  { title: "文件", ids: ["mergePdf", "pdfTools", "imagesToPdf", "ofd", "ocr"] },
  { title: "生活", ids: ["health", "parcel", "meeting", "idPhoto", "markdown", "wifi"] },
];

export function mobileGroupTools() {
  return MOBILE_GROUPS.map((g) => ({
    title: g.title,
    tools: g.ids
      .map((id) => TOOLS.find((t) => t.id === id))
      .filter((t): t is ToolMeta => !!t),
  }));
}
