import { useEffect, useState } from "react";

export type Lang = "zh" | "en";

const KEY = "shoubian.lang";
const listeners = new Set<() => void>();

let currentLang: Lang = "zh";
try {
  const saved = localStorage.getItem(KEY);
  if (saved === "en" || saved === "zh") currentLang = saved;
} catch {
  /* 忽略 */
}

export function getLang(): Lang {
  return currentLang;
}

export function setLang(l: Lang) {
  currentLang = l;
  try {
    localStorage.setItem(KEY, l);
  } catch {
    /* 忽略 */
  }
  listeners.forEach((fn) => fn());
}

/** 订阅语言变化（组件里调一次即可重渲染） */
export function useLang(): Lang {
  const [lang, setLangState] = useState<Lang>(currentLang);
  useEffect(() => {
    const onChange = () => setLangState(currentLang);
    listeners.add(onChange);
    return () => {
      listeners.delete(onChange);
    };
  }, []);
  return lang;
}

const EN: Record<string, string> = {
  // 外壳
  "常用工具 · 文件只在本机处理": "Everyday tools · files stay on your device",
  "关于": "About",
  "搜索工具：PDF、证件照、快递…": "Search tools: PDF, ID photo, parcel…",
  "AI · 医学问答": "AI · Medical Q&A",
  "健康小助手": "Health Assistant",
  "上传体检报告 / 化验单，直接问": "Upload lab reports and just ask",
  "问一问 →": "Ask →",
  "常用": "Quick tools",
  "文件工具": "Files",
  "更多": "More",
  "没有找到相关工具，换个词试试。": "No tools found. Try another keyword.",
  "工具": "Tools",
  "健康": "Health",
  "我的": "Me",
  "设置与软件信息": "Settings & app info",
  "手边 Android 版": "Shoubian for Android",
  "自动检查": "Auto check",
  "检查更新": "Check for updates",
  "自动": "Auto",
  "健康小助手接口": "Health API endpoint",
  "文件保存位置": "Download folder",
  "文件只在本机处理，不上传服务器。": "Everything stays on your device.",
  "语言": "Language",
  "中文": "中文",
  "English": "English",

  // 工具名 / 说明
  "计算器": "Calculator",
  "四则运算 · 括号 · 百分比": "Add, subtract, brackets, percent",
  "日历": "Calendar",
  "公历 · 农历 · 节气": "Gregorian · lunar · solar terms",
  "货币换算": "Currency",
  "实时汇率 · 离线缓存": "Live rates · offline cache",
  "二维码": "QR Code",
  "文字/链接生成二维码 PNG": "Turn text or links into PNG",
  "合并 PDF": "Merge PDF",
  "多个 PDF 排序合并": "Combine PDFs in order",
  "PDF 工具": "PDF Tools",
  "提取 · 删除 · 旋转页面": "Extract, delete, rotate pages",
  "图片转 PDF": "Images to PDF",
  "JPG / PNG 每张一页": "One page per JPG / PNG",
  "MD 文档编辑器": "Markdown Editor",
  "Markdown 实时预览 · 导出 HTML": "Live preview · export HTML",
  "医学问答 · 接口可配置": "Medical Q&A · custom API",
  "单号自动识别 · 物流轨迹": "Auto-detect carrier & track",
  "快递查询": "Parcel Tracking",
  "会议纪要": "Meeting Notes",
  "录音/音频转写 · Markdown": "Transcribe audio to Markdown",
  "证件照": "ID Photo",
  "抠图 · 底色 · 规格裁剪": "Cutout · background · sizing",
  "Wi-Fi 排查": "Wi-Fi Checkup",
  "延迟尖峰 · 信道干扰 · DNS/VPN": "Latency spikes · channel · DNS/VPN",
  "OFD 转换": "OFD to PDF",
  "OFD 转 PDF": "Convert OFD with preview",
  "OCR 识字": "OCR",
  "图片/截图识别中文英文": "Read Chinese & English text",
};

/** 按当前语言替换文案；没有英文条目时回退中文 */
export function t(zh: string): string {
  if (currentLang !== "en") return zh;
  return EN[zh] ?? zh;
}
