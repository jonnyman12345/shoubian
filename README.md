# 手边 Windows 版

手边（macOS 工具集）的 Windows 重写版。架构：**Tauri 2 + Rust 核心 + React/TypeScript 前端**。

## 下载（Windows 10/11 x64，v0.4.0）

安装版（推荐，NSIS）：
- 镜像 1：https://gh-proxy.org/https://github.com/jonnyman12345/shoubian-win/releases/download/v0.4.0/Shoubian_0.4.0_x64-setup.exe
- 镜像 2：https://ghproxy.net/https://github.com/jonnyman12345/shoubian-win/releases/download/v0.4.0/Shoubian_0.4.0_x64-setup.exe

MSI：
- 镜像 1：https://gh-proxy.org/https://github.com/jonnyman12345/shoubian-win/releases/download/v0.4.0/Shoubian_0.4.0_x64_en-US.msi
- 镜像 2：https://ghproxy.net/https://github.com/jonnyman12345/shoubian-win/releases/download/v0.4.0/Shoubian_0.4.0_x64_en-US.msi

界面预览见 `docs/screenshots/`。

当前为 0.4.0 第四批工具：

- 计算器（四则运算、括号、百分比、键盘输入）
- 日历（公历、农历、节气、ISO 周）
- 货币换算（实时汇率 + 本机缓存）
- 二维码（生成 PNG）
- 合并 PDF（排序合并）
- 图片转 PDF（JPG/PNG，A4）
- 批量重命名（查找替换 + 前缀 + 预览）
- PDF 工具（按页码提取、删除、旋转）
- 图片压缩转换（缩放 + JPG/PNG/WebP）
- 压缩解压（ZIP）
- MD 文档编辑器（实时预览 + 保存 .md + 导出 HTML）
- 健康小助手（医学大模型接口，可配置地址/模型/Key）
- 快递查询（单号识别 + 物流轨迹）
- 视频下载（内置 yt-dlp + ffmpeg，支持合并音视频）
- 视频快剪（转 MP4、压缩、截取片段、提取 MP3、去声音）
- OCR 识字（中文/英文图片，tesseract.js，首次需联网下载语言数据）
- 系统信息（CPU、内存、磁盘、系统概况）
- 系统优化（扫描 npm/pip/Gradle/HF/浏览器缓存，移入隔离区）

## 开发

```bash
npm install
npm run tauri dev     # 本地开发（需要 Rust）
npm run build         # 仅前端构建
```

Windows 安装包由 GitHub Actions 的 `windows-latest` 构建（`.github/workflows/windows-build.yml`），产物在 workflow artifacts：

- `src-tauri/target/release/bundle/nsis/*.exe`
- `src-tauri/target/release/bundle/msi/*.msi`

## 结构

```
src/                  React 前端（tools/ 每个工具一个组件）
src-tauri/            Tauri 2 Rust 壳与命令
  src/lib.rs          fetch_rates / write_file / list_dir / rename_batch / read_text_file / zip_create / unzip_to / chat_completion / parcel_query / video_download
  resources/bin/       CI 下载的 yt-dlp.exe 与 ffmpeg.exe（不进 git）
  capabilities/       权限（core + dialog）
.github/workflows/    Windows 构建
```

## 后续

证件照、OFD、会议纪要、电子书、屏幕取色等，按 macOS 版功能逐步移植；sidecar 规划见 `NOTES.md`。
