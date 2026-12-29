手边 Windows 版 0.5.0：第五批，23 个工具。

新增：
- 证件照：去背景、白/蓝/红/灰底、一寸/小一寸/二寸/美国 2×2，缩放与位置微调；首次抠图需联网下载模型
- 屏幕取色：截屏或上传图片，点击画面取色、复制 HEX、最近 10 个颜色
- OFD 转换：内置 Java 运行时与 ofdrw 转换组件，OFD → PDF
- 会议纪要：录音或上传音频，调用 OpenAI 兼容 /audio/transcriptions 转写，保存 Markdown
- 电子书：Z-Library 登录、搜索、下载（需自己的账号）

安装版（NSIS，推荐）：
- 镜像 1：https://gh-proxy.org/https://github.com/jonnyman12345/shoubian-win/releases/download/v0.5.0/Shoubian_0.5.0_x64-setup.exe
- 镜像 2：https://ghproxy.net/https://github.com/jonnyman12345/shoubian-win/releases/download/v0.5.0/Shoubian_0.5.0_x64-setup.exe

MSI：
- 镜像 1：https://gh-proxy.org/https://github.com/jonnyman12345/shoubian-win/releases/download/v0.5.0/Shoubian_0.5.0_x64_en-US.msi
- 镜像 2：https://ghproxy.net/https://github.com/jonnyman12345/shoubian-win/releases/download/v0.5.0/Shoubian_0.5.0_x64_en-US.msi

说明：安装包因新增 Windows Java 运行时与 zlib 组件明显变大。会议纪要/健康小助手/电子书需要自己的接口 Key 或账号。视频快剪目前是基础版（转码/压缩/截取/音频/去声音），去停顿/字幕/水印/审片尚未实现。未签名，首次运行可能被 SmartScreen 拦截。
