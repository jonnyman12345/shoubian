# 手边 Windows 架构笔记

## 目标
在 Windows 10/11 上实现 macOS 手边的全部功能（约 90–95%，硬件传感器等除外）。

## 已定架构
- **壳**：Tauri 2，WebView2，NSIS + MSI 安装包。
- **前端**：React 19 + TypeScript + Vite，工具按 `src/tools/<Tool>.tsx` 拆分。
- **Rust 命令**：`src-tauri/src/lib.rs`，统一走 Tauri IPC；重逻辑后续抽到 `crates/core`。
- **文件导出**：前端生成 bytes → `save` 对话框 → `write_file` 命令落盘。
- **网络**：Rust `reqwest`（rustls），避免 WebView CORS。
- **构建**：本机 macOS 只跑 `npm run build` + `cargo check`；Windows 安装包由 GitHub Actions `windows-latest` 构建。

## 已实现
- 0.1.0：计算器、日历、货币、二维码、合并 PDF、图片转 PDF、批量重命名。
- 0.2.0：新增 PDF 工具（提取/删除/旋转）、图片压缩转换、ZIP 压缩解压、MD 文档编辑器；Rust zip 单元测试通过，PDF 提取输出 `%PDF-1.7` 验证通过。
- 0.6.0：视频快剪补齐：`video_cut_pauses`（silencedetect 解析 + trim/concat 重编码）、`video_burn_subtitle`（临时目录 cwd + 相对 sub.srt 规避 Windows 路径转义）、`video_watermark`（复制字体到临时目录 + drawtext textfile）、`video_review`（ebur128/blackdetect/freezedetect/silencedetect）。ffmpeg 过滤链已用 6s 测试片验证（去停顿输出 3.85s，字幕/水印 exit 0）。共 23 工具。
- 0.5.0：新增证件照（@imgly/background-removal，首次下模型，实测可去背景）、屏幕取色（getDisplayMedia + 上传图片 canvas 取色）、OFD→PDF（ofdrw + Windows JRE，CI 下载 Temurin JRE；`OfdConvert toPdf` 三参，实测 118KB PDF 1 页）、会议纪要（OpenAI 兼容 /audio/transcriptions）、电子书（内置 zlib.exe Windows Go 构建；`zlib_cmd` 调 profile/login/search/download）。共 23 个工具。
- 0.4.0：新增视频快剪（ffmpeg：mp4/compress/trim/mp3/mute，`video_process`）、OCR（tesseract.js，chi_sim+eng，首次联网下语言数据）、系统信息（sysinfo 0.40，`System::new_all()` 返回 Result）、系统优化（`optimize_scan`/`optimize_quarantine`，缓存目录移入 `%LOCALAPPDATA%\ShoubianWin\quarantine`）。cargo test 含 sysinfo_smoke + zip_roundtrip 通过；OCR 英文图片实测识别正确。
- 0.3.0：健康小助手（Rust `chat_completion` OpenAI 兼容）、快递查询（kuaidi100 自动识别+轨迹）、视频下载（yt-dlp.exe + ffmpeg.exe 资源打包，CI 下载；合并格式 `bv*[ext=mp4][vcodec^=avc1]+ba[ext=m4a]/b[ext=mp4]/b`，已验证 727KB mp4）；本机用 `SHOUBIAN_YTDLP` / `SHOUBIAN_FFMPEG` 覆盖路径。

## Sidecar 规划（后续版本）
| 能力 | 方案 |
|---|---|
| 压缩解压 | 7z.exe（7-Zip，LGPL）+ Rust zip |
| 视频下载 | yt-dlp.exe |
| 视频快剪/字幕/水印 | ffmpeg.exe + ffprobe.exe |
| 会议转写 | whisper.cpp（模型按需下载） |
| 证件照/OCR | ONNX Runtime + PaddleOCR / 抠图模型 |
| OFD | Windows jlink Java 21 + ofdrw-converter |
| PDF 转 Word | 嵌入 Python + pdf2docx（或 LibreOffice headless） |
| 电子书 | Go 交叉编译的 zlib.exe |
| 系统信息 | WMI/PDH/DXGI/GetifAddrs；SMART 用 smartctl.exe；温度/风扇 LibreHardwareMonitor（需管理员） |
| 自动更新 | 仅镜像；下载 DMG/EXE 后校验 SHA-256；NSIS；代码签名 |

## 验证
- 前端：`npm run build`；浏览器手动检查计算器/日历/二维码/PDF。
- Rust：`cargo check`；CI Windows 真实构建安装包。
- CI：`.github/workflows/windows-build.yml`，产物为 NSIS exe + MSI。
