手边全平台发布：macOS 0.31.1 / Windows 0.6.0 / Android 0.6.0。

macOS（Apple 芯片 arm64）：
- 镜像 1：https://gh-proxy.org/https://github.com/jonnyman12345/shoubian/releases/download/v0.31.1/Shoubian-0.31.1-arm64.dmg
- 镜像 2：https://ghproxy.net/https://github.com/jonnyman12345/shoubian/releases/download/v0.31.1/Shoubian-0.31.1-arm64.dmg

macOS（Intel x86_64）：
- 镜像 1：https://gh-proxy.org/https://github.com/jonnyman12345/shoubian/releases/download/v0.31.1/Shoubian-0.31.1-x86_64.dmg
- 镜像 2：https://ghproxy.net/https://github.com/jonnyman12345/shoubian/releases/download/v0.31.1/Shoubian-0.31.1-x86_64.dmg

Windows（0.6.3，23 个工具，安装版 NSIS）：
- 镜像 1：https://gh-proxy.org/https://github.com/jonnyman12345/shoubian/releases/download/v0.31.1/Shoubian_0.6.3_x64-setup.exe
- 镜像 2：https://ghproxy.net/https://github.com/jonnyman12345/shoubian/releases/download/v0.31.1/Shoubian_0.6.3_x64-setup.exe

Windows（0.6.3，MSI）：
- 镜像 1：https://gh-proxy.org/https://github.com/jonnyman12345/shoubian/releases/download/v0.31.1/Shoubian_0.6.3_x64_en-US.msi
- 镜像 2：https://ghproxy.net/https://github.com/jonnyman12345/shoubian/releases/download/v0.31.1/Shoubian_0.6.3_x64_en-US.msi

Android（0.6.3，arm64，13 个移动端工具，release 签名；健康小助手支持图片/报告上传与流式回复；应用内更新）：
- 镜像 1：https://gh-proxy.org/https://github.com/jonnyman12345/shoubian/releases/download/v0.31.1/Shoubian-0.6.3-android-arm64.apk
- 镜像 2：https://ghproxy.net/https://github.com/jonnyman12345/shoubian/releases/download/v0.31.1/Shoubian-0.6.3-android-arm64.apk

说明：
- macOS 自动更新按当前芯片选择 arm64 / x86_64 安装包；Intel 版内置 x86_64 Java 运行时、zlib 与 smartctl，macmon 仅 Apple 芯片可用。
- Windows 版包含全部 23 个工具（视频下载/快剪、OFD、电子书、系统信息等）；需要自己填接口 Key 或账号。
- Android 版包含 13 个移动端工具，不含视频/OFD/系统/电子书；文件导出到应用下载目录的 Shoubian 文件夹。
- Windows/Android 源码在仓库 `windows/` 目录；Windows 版未签名，首次运行可能被 SmartScreen 拦截。

0.6.1：健康小助手支持图片/报告/拍照上传（多模态）；Android 允许明文 HTTP；Windows/Android 增加首页「检查更新」→ 下载 → 安装（Android 会打开系统安装界面，首次需允许安装未知应用）。

0.6.3：健康小助手回复改为流式输出（边生成边显示）；图片/报告多模态上传；Android 允许明文 HTTP；首页「检查更新」→ 下载 → 安装（Windows 静默安装并退出，Android 打开系统安装器）。

0.6.3：Windows / Android 启动时自动检测更新，发现新版本自动弹出更新提示（可稍后/立即更新）；更新包从国内镜像下载。
