# 手边 Windows 版

手边（macOS 工具集）的 Windows 重写版。架构：**Tauri 2 + Rust 核心 + React/TypeScript 前端**。

## 下载（Windows 10/11 x64，v0.1.0）

安装版（推荐，NSIS）：
- 镜像 1：https://gh-proxy.org/https://github.com/jonnyman12345/shoubian-win/releases/download/v0.1.0/Shoubian_0.1.0_x64-setup.exe
- 镜像 2：https://ghproxy.net/https://github.com/jonnyman12345/shoubian-win/releases/download/v0.1.0/Shoubian_0.1.0_x64-setup.exe

MSI：
- 镜像 1：https://gh-proxy.org/https://github.com/jonnyman12345/shoubian-win/releases/download/v0.1.0/Shoubian_0.1.0_x64_en-US.msi
- 镜像 2：https://ghproxy.net/https://github.com/jonnyman12345/shoubian-win/releases/download/v0.1.0/Shoubian_0.1.0_x64_en-US.msi

界面预览见 `docs/screenshots/`。

当前为 0.1.0 第一批工具：

- 计算器（四则运算、括号、百分比、键盘输入）
- 日历（公历、农历、节气、ISO 周）
- 货币换算（实时汇率 + 本机缓存）
- 二维码（生成 PNG）
- 合并 PDF（排序合并）
- 图片转 PDF（JPG/PNG，A4）
- 批量重命名（查找替换 + 前缀 + 预览）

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
  src/lib.rs          fetch_rates / write_file / list_dir / rename_batch
  capabilities/       权限（core + dialog）
.github/workflows/    Windows 构建
```

## 后续

压缩解压、视频下载/快剪、OCR、OFD、证件照、会议纪要、电子书、健康小助手、系统信息等，按 macOS 版功能逐步移植；sidecar 规划见 `NOTES.md`。
