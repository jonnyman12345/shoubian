# 手边

[简体中文](README.md) | [English](README.en.md)

> **全平台仓库**：macOS 版（根目录 SwiftUI 工程）、Windows 版与 Android 版（`windows/` 目录，Tauri 2 + Rust + React）。  
> 最新 Release `v0.31.1` 已合并三端安装包：macOS arm64 / x86_64 DMG、Windows 0.6.0 exe/MSI、Android 0.6.0 APK。  
> 下载：https://github.com/jonnyman12345/shoubian/releases/tag/v0.31.1

macOS 常用工具合集（原生 SwiftUI，Apple 芯片与 Intel，macOS 14+）。已包含工具：**OFD 阅读 / 打印**、**图片转 PDF**、**证件照**、**快递查询**、**压缩解压**、**视频下载**、**视频快剪**、**会议纪要**、**MD文档编辑器**、**全球货币换算**、**系统信息**、**系统优化**、**计算器**、**日历**、**健康小助手**、**电子书**、**PDF 工具**、**截图识字**、**图片压缩转换**、**屏幕取色**、**二维码工具**、**批量重命名**。文件只在本机处理；快递查询仅将单号发送至快递100（部分单号回退极数本源）；货币换算会联网获取实时汇率；视频快剪调用本机 ffmpeg；会议纪要本地用 Whisper 转写，翻译时联网；健康小助手会把上传的报告和问题发送到医学大模型接口；电子书通过内置 zlib 命令行访问 Z-Library（需登录自己的账号）。

## 下载

**文件只通过国内镜像下载**（应用内自动更新也只走镜像，不使用 GitHub 直连）：
- 国内加速镜像 1（gh-proxy.org）：https://gh-proxy.org/https://github.com/jonnyman12345/shoubian/releases/download/v0.31.0/Shoubian-0.31.0-arm64.dmg
- 国内加速镜像 2（ghproxy.net）：https://ghproxy.net/https://github.com/jonnyman12345/shoubian/releases/download/v0.31.0/Shoubian-0.31.0-arm64.dmg
- 发布说明（仅查看更新内容）：https://github.com/jonnyman12345/shoubian/releases

> 镜像用法：在 `https://` 后直接拼接原始 GitHub 下载地址；镜像仅加速 Release 文件下载与仓库克隆，GitHub 网页/Issues 仍需要代理。

![首页](docs/screenshots/home.png)

## 自动更新

- **每次启动自动检查更新**（默认开启；发现新版本会直接弹窗提示「发现新版本 vX.Y.Z」+ 更新说明 + 稍后 / 下载并安装），也可在「设置」里点「检查更新」或菜单栏「手边 → 检查更新…」
- 更新源是 GitHub Releases 最新版本（`jonnyman12345/shoubian`）：比较 tag 版本号，下载最近 asset 里的 `arm64.dmg`
- 下载后校验 GitHub 提供的 SHA-256，再用 `hdiutil` 挂载、拷贝新 app、退出并自动替换重启
- 有新版本时左下角「设置」旁会出现橙色小点；设置弹窗里显示版本号、更新说明和「下载并安装」
- **替换后自动关闭旧实例**：安装脚本等待旧进程退出，若被弹窗卡住最多等 4 秒后主动结束旧进程再打开新版，避免新旧两个手边同时运行
- **文件只走国内镜像**：版本查询先走 `gh-proxy.org` 镜像 API；DMG 下载只使用国内镜像 `gh-proxy.org` → `ghproxy.net`，两个镜像都失败时直接提示稍后重试，不使用 GitHub 直连；设置里的「在浏览器用镜像下载」也打开镜像地址
- **403 容错**：GitHub API 未登录调用有每小时 60 次限制（共享代理出口容易 403），API 失败会自动改从公开的 `releases/latest` 网页和 `expanded_assets` 获取最新版本与 DMG 下载地址（不经过 API、无频率限制）；设置里也始终有「在浏览器用镜像下载」
- 注意：app 需要放在可写的文件夹（如 /Applications）；替换失败会给出中文/英文提示

![Auto update](docs/screenshots/auto-update.png)

## 界面语言（中文 / English）

- 首次启动跟随系统语言（中文系统显示中文，其他系统显示英文）
- 左下角「设置 / Settings」→ 语言选择「简体中文 / English」，切换后自动重新打开手边生效
- 英文覆盖全部工具界面（导航、首页、设置、压缩解压、快递查询、货币换算、视频下载、视频快剪各模块、会议纪要、图片转 PDF、证件照与排版、Markdown 编辑器、OFD 阅读）以及动态状态/错误提示；语言包在 `Resources/en.lproj/Localizable.strings`
- 仍保留中文的只有外部数据与用户内容：快递100 返回的物流轨迹、文件名/最近打开记录、Markdown 示例文档正文
- 切换语言机制：写入 `AppleLanguages` 并自动重启（SwiftUI 的 LocalizedStringKey 在启动时按 Bundle 本地化选定，运行时改 Bundle 不生效）
- App 图标与英文界面 logo 重新设计为白色圆头 S 标志（蓝渐变圆角方底），中文界面仍用「手」字

![English home](docs/screenshots/english-home.png)
![Settings language](docs/screenshots/english-settings.png)
![English video cut](docs/screenshots/english-video-cut.png)

## 功能

### OFD 阅读
- 打开电子发票 / OFD 文档（点击选择或把 `.ofd` 拖进窗口）
- 内置转换组件把 OFD 转为 PDF，再由系统 PDFKit 渲染：左侧页缩略图、中间页面预览
- 悬浮工具条：缩小 / 缩放比例 / 放大 / 适应宽度 / 旋转 / 上一页 / 页码 / 下一页
- **打印**：调用 macOS 系统打印面板（打印机、份数、页面范围、预览）
- 打开后可拖入/切换其它 OFD；最近打开会记录

![OFD 阅读](docs/screenshots/ofd.png)

### 图片转 PDF
- 拖入图片或整个文件夹，或点击选择（JPG / PNG / HEIC / TIFF / GIF / BMP / WebP）
- 列表显示真实缩略图、文件名、分辨率与大小
- 拖动左侧手柄调整顺序；每张可左旋 / 右旋、移除；可继续添加
- 右侧「输出设置」：
  - 页面尺寸：A4 / Letter / 跟随图片尺寸
  - 方向：自动 / 纵向 / 横向
  - 图片适配：适应页面（留白）/ 填充裁切 / 原始大小（不放大）
  - 页边距：无 / 小 / 中
  - 每页图片：1 / 2 / 3 张每页
  - 输出文件名、保存位置（默认 `~/Downloads`）、生成后在访达中显示
- 后台线程生成 PDF，带进度条；完成后提示并可「在访达中显示」

![图片转 PDF](docs/screenshots/images-to-pdf.png)

### 证件照
- 选择或拖入一张正面照片，自动分析：人脸检测、主体抠图
- **自动抠图换底**：Vision 前景实例蒙版 + CoreImage 合成，可选 白底 / 蓝底 / 红底（保留原背景开关可关闭抠图）
- **人脸自动构图**：按最大人脸自动缩放居中；右侧「缩放 / 左右 / 上下」滑块可微调，「自动对准」一键重置
- **标准规格库（47 项，按地区分组选择）**，每个规格带说明（背景颜色建议、头部高度要求）和 300 DPI 像素尺寸：
  - **中国证件**：一寸 25×35、小一寸 22×32、大一寸 33×48、二寸 35×49、小二寸 35×45、社保卡 26×32、中国护照 33×48、香港护照 40×50、台湾护照 35×45
  - **亚洲**：日本 45×45；韩国 / 新加坡 / 泰国 / 印尼 / 菲律宾 / 柬埔寨 / 斯里兰卡 / 巴基斯坦 / 尼泊尔 / 哈萨克斯坦 35×45；马来西亚 35×50；越南 40×60；孟加拉 45×55；印度 2×2 in
  - **欧洲**：申根 35×45（法 / 德 / 意 / 西 / 荷 / 瑞士等）、英国 35×45、爱尔兰 35×45、俄罗斯 35×45、土耳其 50×60、乌克兰 35×45、塞尔维亚 35×45
  - **美洲**：美国 2×2 in；加拿大 / 墨西哥 / 智利 / 哥伦比亚 / 秘鲁 35×45；巴西 50×70
  - **大洋洲**：澳大利亚 35×45、新西兰 35×45
  - **中东与非洲**：阿联酋 43×55、沙特 40×60、卡塔尔 40×60、以色列 50×50、伊朗 35×45、南非 35×45、埃及 40×60
- 导出 JPG（质量 0.95）或 PNG，写入 300 DPI 元数据；文件名 / 保存位置可改，保存后可自动在访达中显示并记入最近使用
- 未检测到人脸时自动退回到居中裁切，可用滑块手动定位

![证件照](docs/screenshots/idphoto.png)

#### 排版打印（6 寸相纸）
证件照页右上角「排版打印…」打开排版弹窗：
- **排版方案**：
  - 8 张一寸（2 × 4，25×35 mm）
  - 4 张二寸（2 × 2，35×49 mm）
  - **当前规格自动排版**：证件照页选任意规格（全部 47 种：各国签证 / 护照 / 社保证件等）后打开排版，自动计算 6 寸相纸可排下的最大网格（比较纵向 102×152 与横向 152×102，取张数更多的方向，并列优先纵向）。例如：日本 45×45 → 2×3（6 张）、越南 40×60 → 2×2（4 张）、美国 2×2 in → 1×2（2 张）、一寸自动 → 3×4（12 张）
  - 自动居中排在 6 寸相纸（4R，102 × 152 mm）上，间距 2 mm，300 DPI
- **裁切线**：可开关；开启时沿每张照片边缘绘制细深灰线，方便裁剪
- **导出**：JPG（1205 × 1795 px，300 DPI）或 PDF（页面 102 × 152 mm，内嵌 300 DPI 图像）
- **打印**：调用系统打印面板，默认纸张设为 6 寸、100% 比例、无边距、居中；建议打印机选「无边距 / 实际大小」
- 保存到指定目录，可自动在访达中显示；排版保存也会记入最近使用
- 命令行：`--idphoto-sheet-preview 照片.jpg 输出.jpg` 生成 6 寸排版图；`--idphoto-sheet 照片.jpg` 直接打开排版弹窗

![证件照排版打印](docs/screenshots/idphoto-sheet.png)

其他规格自动排版示例（日本签证 45 × 45 mm → 2 × 3，共 6 张）：

![日本签证自动排版](docs/screenshots/idphoto-sheet-jp.jpg)

### 快递查询
- 输入或粘贴快递单号（搜索框「粘贴」按钮或 ⌘V），回车或点「查询」
- 自动识别快递公司（带 Cookie 预热 + 前缀规则兜底），也可手动指定；右侧可填「手机号后四位（选填）」——顺丰 / 中通 / 极兔等隐私面单需要收/寄件人手机尾号
- 国内支持：
  - 国内：顺丰、中通、圆通、申通、韵达、EMS、中国邮政、京东物流、极兔、德邦、百世、天天、宅急送
  - 国际：DHL、UPS、FedEx、USPS、TNT、澳大利亚邮政、国际邮政
- 物流时间轴：最新一条高亮显示，包含时间、地点、快递员/网点描述；状态标签（已签收 / 派件中 / 运输中 / 已揽收 / 疑难件 / 退签 / 退回 / 转投 / 拒签）
- 结果操作：刷新查询、复制物流信息、复制单号
- 最近查询历史（最多 12 条，仅保存在本机）+ 备注名称；点击历史重新查询；首页「最近使用」也能一键再查
- 数据来源：主源快递100 公共查询接口（免 Key，应用内固定直连直连，先访问首页取 WWWID/csrf Cookie 再查）；**当快递100 返回「查无结果」/被限流时自动用备用源极数本源（`v1.apizero.cn/api/express`，免费版支持圆通/申通/顺丰/中通/极兔/韵达）重查**并展示真实轨迹
- 修正：快递100 对查不到的单号会返回 `state=3 + 单条「查无结果」`，以前被误判为「已签收」；现在识别为查无结果并走备用源/给出明确提示，不再伪造签收
- 手机号尾号只用于本次查询参数，不保存；查询需联网，仅单号发送至快递100 / 极数本源

![快递查询](docs/screenshots/parcel.png)

### 压缩解压
内置 7-Zip 引擎（`vendor/7zip/7zz` 23.01 arm64），本机处理不上传：
- **压缩**：拖入任意文件 / 文件夹（保留目录结构），可选 **ZIP / 7Z / TAR / TAR.GZ / TAR.BZ2 / TAR.XZ**；可改文件名与保存位置，压缩后在访达中显示
- **解压**：拖入或选择压缩包，自动显示格式、大小与条目列表（最多预览 200 项），默认解压到同目录同名文件夹（重名自动加 `(2)`），可更换位置
- 支持解压 **ZIP / RAR / RAR5 / 7Z / TAR / GZ / TGZ / BZ2 / XZ / ISO / CAB / DMG / WIM / LZH / XAR / CPIO** 等 7-Zip 支持的归档格式；支持加密压缩包（输入密码）
- 任意页面拖入压缩包自动跳转解压；在压缩解压页拖入普通文件则加入压缩列表
- 全部在本机处理，不上传

![压缩文件](docs/screenshots/archive-compress.png)

![解压文件](docs/screenshots/archive-extract.png)

### 视频下载
内置 yt-dlp（`vendor/ytdlp/yt-dlp` 2026.12.12），粘贴链接即可解析并下载平台原始视频流（无水印）：
- **支持平台**：YouTube、小红书、抖音、TikTok、哔哩哔哩、微博、Instagram、X、Facebook、Vimeo 等 1000+ 网站（取决于 yt-dlp 支持）
- **分享链接 / 文案**：直接粘贴整段分享文案即可，自动提取链接并展开短链：
  - 抖音 `v.douyin.com/xxxx` → 自动直连展开短链并规范化为 `www.douyin.com/video/<id>`，走内置的 `ttwid + x-tt-argus` 详情接口通道解析（免 Cookie，可选择最佳 / 1080p / 720p 等清晰度）；若接口变更会自动回退到 yt-dlp（此时可选浏览器 Cookie）
  - 小红书 `xhslink.com/...` → 自动展开为 `xiaohongshu.com/discovery/item/<id>?xsec_token=...`（保留访问令牌）；部分笔记仍需浏览器 Cookie
- **清晰度**：最佳画质（自动合并）、1080p、720p、480p、360p、仅音频（M4A）；清晰度取决于源视频实际提供的格式
- 解析后显示标题、平台、作者、时长、链接与缩略图；下载时显示实时进度百分比，可取消
- 音视频合并需要系统 **ffmpeg**（自动在 `/opt/homebrew/bin`、`/usr/local/bin`、`/usr/bin` 查找；无 ffmpeg 时退回单文件格式，最高通常 720p）
- **网络代理**：默认读取 macOS 系统代理并传给 yt-dlp，可在右侧修改或关闭直连
- **Cookie**：可选 Chrome / Safari / Edge / Firefox / Brave，读取本机浏览器已登录会话（首次可能弹钥匙串授权）
- 下载完成后可自动在访达中显示，并记入最近使用

> 仅用于下载你有权保存的公开内容（如自己的作品、已获授权或允许下载的素材）；不支持 DRM / 付费 / 私密内容，请遵守平台条款与版权。

![视频下载](docs/screenshots/video.png)

### MD文档编辑器（Markdown）
打开或新建 `.md` 文件，左侧写源码、右侧实时预览，支持导出发送用的 PDF 与可继续编辑的 Word：

- **编辑**：等宽字体源码编辑；「编辑 / 分栏 / 预览」三种视图切换；新建、打开、保存（首次保存询问位置）；标题栏显示字数、行数与未保存标记
- **预览**：原生 SwiftUI 渲染（不依赖 WebKit）——标题层级、**粗体**、*斜体*、~~删除线~~、`行内代码`、代码块、无序 / 有序 / 任务列表、引用、表格、分隔线、链接
- **导出 PDF**：A4 分页（CoreGraphics + CoreText 原生排版），保留标题分隔线、代码块底色、引用块、表格网格；长文自动分页
- **导出 Word**：生成标准 `.docx`（OOXML，无需 Office），含 Heading 1–6 样式、列表、引用、代码块、表格，可继续在 Word / Pages 中编辑
- **拖入打开**：把 `.md` / `.markdown` / `.txt` 文件拖进窗口自动进入编辑器；最近使用会记录打开与导出的文件
- 所有解析与导出均在本机完成

![MD文档编辑器](docs/screenshots/markdown.png)

### 全球货币换算（实时外汇牌价）
输入金额、选择币种，按实时外汇牌价换算；侧栏「货币换算」进入：

- **实时牌价**：打开页面自动获取最新汇率（ExchangeRate-API，覆盖 166 种货币），联网失败时自动尝试系统代理；每 15 分钟检查一次，数据过期自动刷新
- **换算**：金额输入（大字号、仅允许数字与小数点）、来源 / 目标币种下拉（常用 + 全部货币，带国旗与中文名）、一键交换方向；显示换算结果、正向与反向汇率；快捷金额 100 / 1,000 / 1 万 / 10 万
- **常用牌价表**：以当前来源货币为基准列出常用币种牌价（CNY / EUR / JPY / HKD / GBP / NZD 等），点击任意一行设为换算目标
- **设置**：小数位 2 / 4 / 6 位、自动刷新开关、更新时间 / 下次更新 / 覆盖货币数、手动「刷新汇率」
- **离线缓存**：上次获取的牌价保存在本机，断网或接口不可用时仍可继续换算
- 说明：汇率仅供参考，银行柜台 / 卡组织实际牌价可能含点差

![全球货币换算](docs/screenshots/currency.png)

### 视频快剪（去停顿 / 分割 / 混剪 / 字幕 / 水印 / 转换 / 审片）
参考开源项目「非丨剪」的视频工序，用 SwiftUI + 本机 ffmpeg / Whisper 语音模型重写为手边风格；侧栏「视频快剪」进入。七个工序（字幕的翻译需联网）：

- **去停顿**：解码成 16 kHz 单声道分析 20 ms 音量帧，按说话音量自适应定静音线；三档可选（稳健只剪 0.8 秒以上长停顿 / 精炼 0.25 秒 / 紧凑 0.15 秒）；拖入视频后立刻给出「12.0 秒 → 9.2 秒，省 2.8 秒」预估；成品 `原名_精炼.mp4`，段间带极短淡入淡出，画面和声音一起裁
- **分割**：按固定时长（默认 30 秒）或按镜头切换（ffmpeg `scene > 0.35` 检测）切成多段，输出到 `原名_分割` 文件夹，H.264 MP4
- **混剪**：拖入素材文件夹，设定成片时长（秒），按文件名顺序或乱序取片段拼成一条；可静音导出；按第一个素材的分辨率输出（最长边 ≤ 1920），30 fps
- **字幕**：点「视频转字幕」读取**当前已加载的视频**（不是麦克风，只识别第一条）转成 SRT：**优先用本机 Whisper 模型**（`mlx_whisper` + `mlx-community/whisper-large-v3-turbo`，约 1.6 GB，识别带标点；长视频每 5 分钟切段识别后合并时间轴），模型没装好时自动退回 Apple 语音识别（右栏「语音识别模型」会显示未安装，并提供「一键安装 Whisper 环境」：自动建 ~/.whisper_venv、装 mlx-whisper、从 hf-mirror 下载模型）；识别语言可选 中文 / English / 日本語 / 한국어；「翻译为」可选 中文 / English / 日本語 / 한국어，「翻译字幕」或转字幕时自动接着翻译：**优先用大模型整批翻译**（OpenAI 兼容 `/v1/chat/completions`，右栏「大模型翻译」可配接口地址 / 模型 / API Key，默认指向本机 Strata 并自动读取其 api_key；每 24 条一批、要求 `编号|译文` 行行对应，对不上会重试一次，失败自动回退 Google → MyMemory；都失败保留原字幕）；也可导入 / 粘贴 / 编辑 SRT；选字号（小 / 中 / 大）后点「烧录字幕」，生成 ASS 样式（白字黑边、底部居中）再用 libass 压进画面，成品 `原名_字幕.mp4`
- **水印**：文字或图片水印，位置可选 左上 / 右上 / 居中 / 左下 / 右下；文字可调字号、白色 / 黑色、不透明度（自动加描边）；图片可调「占画面宽度」百分比与不透明度（建议透明底 PNG）；输出 `原名_水印.mp4`
- **转换**：视频转 H.264 MP4，或只提取声音为 M4A / MP3（192 kbps）
- **审片**：逐项检查整体响度（EBU R128）、峰值爆音、忽大忽小、开头结尾无声、黑屏 / 定格、分辨率、码率、拍摄地点与平台视频编号；给出「可以发 / 要你看 N 处」结论；声音偏小或偏响时可一键调到 -16 LUFS 另存
- **交互**：拖入视频 / 文件夹即可开始（任意页面拖入视频都会跳到视频快剪）；支持多文件批量、进度条与「停止」；成品存到 `下载/视频快剪/`，重名自动加序号，原文件不动
- **后续版本**（界面右栏已列出）：加壳、运镜、整理、觅音、机位、补录 / 去口误

![视频快剪](docs/screenshots/video-cut.png)
![视频快剪 · 审片](docs/screenshots/video-cut-review.png)
![视频快剪 · 字幕](docs/screenshots/video-cut-subtitle.png)
![视频快剪 · 字幕翻译](docs/screenshots/video-cut-subtitle-translate.png)
![视频快剪 · 大模型翻译设置](docs/screenshots/video-cut-llm.png)
![视频快剪 · Whisper 环境一键安装](docs/screenshots/video-cut-whisper-setup.png)
![视频快剪 · 水印](docs/screenshots/video-cut-watermark.png)

### 会议纪要（录音转文字 · 多语言翻译 · 导出 Word）
侧栏「会议纪要」进入，面向会议录音整理：**录音文件转文字、话筒直录转文字、全球语言识别、翻译成任意语言、导出 Word**。

- **导入录音文件**：点「导入录音…」或把音频拖进窗口（MP3 / M4A / WAV / AAC / FLAC / OGG / OPUS / MP4 等），自动开始转写
- **话筒直录（边说边转）**：点蓝色话筒（或「开始录音」）开始录音，**每 5 秒识别一段，一边说一边出文字**（AVAudioEngine 采集 → 16 kHz PCM → 本机 Whisper，首段约 3-4 秒出字）；选好「翻译为」后每段转写完同步实时翻译，原文/译文都随说话增长。实时显示时长和音量条；点「停止录音」自动完成最后一段。首次使用会请求麦克风权限（`NSMicrophoneUsageDescription`），录音保存为 `~/Downloads/手边会议纪要/录音-*.wav`
- **全球语言识别**：识别语言支持「自动检测」+ 约 100 种语言（Whisper large-v3-turbo：中、英、日、韩、法、德、西、葡、俄、阿、印地、泰、越、印尼、土耳其、荷兰、乌克兰、波兰、捷克、北欧、希腊、希伯来、波斯、印地语系、东南亚等）；自动检测可处理中英混说、多语言会议
- **本地 Whisper 转写**：与视频快剪共用 Whisper 环境（`~/.whisper_venv/bin/mlx_whisper` + `whisper-large-v3-turbo`），长录音每 5 分钟切段识别再合并为段落；没装好时右栏有「一键安装 Whisper 环境」；转写全部在本机完成，录音不上传
- **翻译成任意语言**：右侧「翻译为」可选 90+ 种目标语言（简/繁中文、English、日本語、한국어、Français、Deutsch、Español、Português、Русский、العربية、हिन्दी、ไทย、Tiếng Việt、Bahasa Indonesia 等），点「翻译全文」；也可勾选「转写完成后自动翻译」
  - **独立的大模型接口设置**：会议纪要有自己的「大模型接口」区（接口地址 / 模型 / API Key / 测试连接，保存在 `shoubian.meeting.llm.*`），与视频快剪互不影响；首次使用会沿用原来的视频快剪配置作为默认值
  - 优先用大模型翻译（OpenAI 兼容 `/v1/chat/completions`），失败/关闭时自动回退 Google → MyMemory 免费翻译（需要联网）；实时录音时若已选目标语言，每段转写后会自动翻译
  - 转写/译文都可在文本框里直接编辑，可复制；原文/译文标签切换
- **导出 Word 文档**：点「导出 Word 文档…」或底栏按钮，生成 `.docx`（`MarkdownDocx` OOXML 生成，可用 Microsoft Word / Pages / WPS 打开）；有译文时文档同时包含「转写原文」和「译文」两节，并带生成时间、来源文件、识别语言、译文语言；默认保存到 `~/Downloads/手边会议纪要/`
- **界面**：浅色三栏；左侧录音卡片 + 原文/译文编辑区，右侧识别语言 / Whisper 状态 / 翻译 / 导出 / 说明；底部状态栏显示进度和「停止」
- 说明：录音和转写只在本机；翻译需要联网（大模型接口或免费接口）；转写 1 小时录音约几分钟

![会议纪要](docs/screenshots/meeting-minutes.png)
![会议纪要 · 英文界面](docs/screenshots/meeting-minutes-en.png)

### 系统信息（参考 Stats 的实时监控面板）
侧栏「工具」第一项「系统信息」进入，参照 [exelban/stats](https://github.com/exelban/stats) 的监控模块重新设计，全部在本机读取，不联网、不上传。

- **CPU**：总占用、每逻辑核心柱状占用、1/5/15 分钟负载与实时趋势曲线
- **GPU**：利用率、GPU 核心数、统一内存占用与趋势（读取自 IOAccelerator）
- **内存**：已用 / 总量（活动监视器口径：App 内存 + 联动 + 压缩内存）、内存压力、交换区与趋势
- **磁盘**：根卷容量、已用 / 可用，以及实时读写速率曲线（IOBlockStorageDriver）
- **电池**：电量、充电状态、预计时间；支持时显示健康度、循环次数与温度
- **传感器 / 热状态**：macOS 热状态（正常 / 偏热 / 较热 / 过热）、内存压力、运行时间与已记录采样点
- **网络信息**：活动网卡、IP/掩码、网关、DNS、MAC、上下行实时吞吐曲线、累计流量
- **系统概况**：主机名、芯片、GPU、机型、核心数、macOS 版本、运行时间、负载、网络信息、内存压力与热状态
- **历史曲线**：最多保留 90000 个采样点，支持 实时 / 1h / 6h / 12h / 24h 区间；卡片显示最近 60 个点；刷新间隔 1 / 2 / 5 秒
- **右栏**：刷新间隔、自动刷新、立即刷新、复制系统信息（含 GPU / 磁盘读写 / 电池详情 / 热状态）
- 实现：`SystemInfoStore.swift`（`host_processor_info`、`host_statistics64`、IOKit `IOAccelerator` / `IOBlockStorageDriver` / `AppleSmartBattery`、`IOKit.ps`、`sysctlbyname`）、`SystemInfoView.swift`（Canvas 趋势图、每核心柱状图）
- CLI 验证：`--sysinfo-test` 打印 CPU / GPU / 内存 / 磁盘读写 / 热状态 / 网络 / 历史点数并输出 `SYSINFO OK`

**模块详情页**（点击任意监控卡片进入，顶部可在 CPU / GPU / 内存 / 磁盘 / 传感器 / 网络之间切换，时间范围支持 实时 / 1h / 6h / 12h / 24h）：

- **CPU**：占用环、系统/用户/闲置占比条、1/5/15 分钟平均负载、**所有/能效/性能核心实时频率**、负载历史、每核心柱状占用（区分性能核/能效核）、高占用进程（进程名、PID、CPU%）
- **GPU**：利用率环、核心数/显存/已分配内存、FPS、ANE 功耗、GPU 温度、利用率/显存/FPS 历史曲线
- **内存**：App / 联动 / 压缩内存分段条、可用内存、历史曲线、内存压力与压力历史、交换区与历史、高占用进程（按活动监视器 phys_footprint 口径）
- **磁盘**：卷用量环、全部已挂载卷（含容量/剩余/文件系统）、读写历史曲线、详细信息（实时读写、累计读写、型号、连接类型、BSD 名称）、SMART（温度、健康度、累计读写、电源循环、通电小时数、非正常关机、介质错误等，内置 smartctl）、高占用磁盘进程读写速率
- **传感器 / 热状态**：热状态环、CPU/GPU 平均温度、风扇转速、内存压力、电池温度与采样点
- **网络**：上传/下载速率、延迟/抖动、吞吐历史、连接历史格子图、详细信息与接口（Wi-Fi 标准、安全、频道、信号、速率）、地址、高占用网络进程（nettop 采样）

![系统信息](docs/screenshots/system-info.png)
![系统信息 · 英文界面](docs/screenshots/system-info-en.png)
![系统信息 · CPU 详情页](docs/screenshots/system-info-cpu.png)
![系统信息 · 磁盘详情页](docs/screenshots/system-info-disk.png)
![系统信息 · 内存详情页](docs/screenshots/system-info-memory.png)
![系统信息 · 传感器详情页](docs/screenshots/system-info-sensors.png)

### 系统优化
侧栏「系统优化」进入，参照 Pruneo / System Data Unpacked 的思路，扫描 macOS 常见占用并安全清理（全部在本机）：

- **扫描范围**：应用缓存、日志、Xcode DerivedData / Archives / iOS DeviceSupport、模拟器缓存、Homebrew / Gradle / Maven / npm / Yarn / pnpm / uv / pip / Go 缓存、HuggingFace / Ollama / LM Studio 模型、Adobe / Final Cut / DaVinci Resolve 创意缓存、Docker 数据（受保护）、较大的 Application Support 与沙盒容器目录
- **三级安全标签**：绿色「安全」（可自动重建）、橙色「需确认」（包含个人数据，先确认）、灰色「锁定」（受保护或需手动命令，App 不移动）
- **隔离区优先**：所有清理都先移入 `~/Library/Application Support/Shoubian/Quarantine`，默认保留 48 小时（可选 24 小时 / 48 小时 / 7 天 / 30 天），期间可在右侧「隔离区」一键恢复；清空隔离区或到期后才真正释放空间
- **硬编码保护**：系统文件、SSH/GPG 密钥、Keychain、iCloud Drive、邮件/信息、照片库、`.git`、`.env`、Docker.raw 等路径永不扫描/移动；符号链接与受保护路径在清理前再次校验
- **列表与筛选**：显示大小、路径、说明与等级；支持 全部 / 安全 / 需确认 / 锁定 筛选、搜索、选择安全项、清空选择
- **确认与结果**：清理前确认框逐项列出大小；完成后显示隔离数量、大小与日志，并可在隔离区恢复/清空
- **跳过媒体目录**：Music / Photos / TV / Podcasts / MobileSync 等目录不扫描，避免触发 macOS 媒体库权限弹窗
- CLI 验证：`--optimize-test` 输出扫描统计 + `OPTIMIZE OK`；`--optimize-quarantine-test` 验证隔离、索引、恢复与受保护路径拦截 + `QUARANTINE OK`

![系统优化](docs/screenshots/system-optimize.png)

### 计算器
侧栏「计算器」进入，浅色原生计算器：
- 支持加、减、乘、除、小数、百分比和正负号，输入时实时显示计算结果
- 按「=」计算并加入历史记录（最近 30 条）；点击历史项可把结果填回输入框
- 支持键盘输入数字和运算符，Backspace 退格，Esc 清除
- 全部在本机计算，不联网
- CLI 验证：`--calculator-test`

### 日历
侧栏「日历」进入，月历视图：
- 月历网格，周一为一周开始；可切换上个月 / 下个月 / 回到今天，点击任意日期查看详情
- 每个日期下方显示农历日期（初一、初二……）或节日：元旦、春节、元宵、端午、七夕、中秋、重阳、腊八、除夕、妇女节、劳动节、儿童节、国庆等
- 右侧显示选中日期的完整日期、农历、ISO 日期、星期、本月天数、年中第几天、周数，可一键复制日期
- 全部在本机计算，不联网
- CLI 验证：`--calendar-test`

### 电子书（Z-Library）
侧栏「电子书」进入，集成 [heartleo/zlib](https://github.com/heartleo/zlib)（v0.0.19，MIT）作为内置命令行组件：

- **登录**：打开时自动执行 `zlib doctor --json` 检测可用域名并填入登录域名；输入邮箱与密码即可登录。登录会话由 zlib 保存在本机 `~/.config/zlib`，手边不保存密码
- **多种搜索条件**：按书名、作者、ISBN 或 DOI 搜索；可切换 **书籍 / 文章**；格式多选（EPUB / PDF / MOBI / AZW3 / TXT / DJVU / FB2 / RTF / LIT 等）、语言多选（中文 / 英文 / 日文 / 韩文 / 法文 / 德文 / 西班牙文 / 俄文等 15 种）、出版年份起止、精确匹配、排序（默认 / 最热门 / 最佳匹配 / 最近添加 / 标题 A–Z / 标题 Z–A / 年份 / 文件最大 / 文件最小）；变化后自动重新搜索，可一键重置；每页 20 条，显示封面、作者、年份、出版社、格式和大小
- **下载**：选择下载目录（默认 `~/Downloads/电子书`），调用 `zlib download <id:hash> --dir <目录> --json`；显示下载进度与完成提示，可直接在访达中显示
- **账户**：右侧显示昵称、邮箱、Premium 与今日剩余下载额度，可退出登录
- **说明**：搜索和下载都需要登录自己的 Z-Library 账号；会话与下载文件只保存在本机；下载内容仅供个人学习，请遵守所在地区版权规定
- CLI 验证：`--zlib-test` 验证内置二进制与可用域名；`--zlib-test "dune"` 在已登录时验证搜索并打印前 3 条书目

![电子书](docs/screenshots/ebook.png)

### 健康小助手
侧栏「健康小助手」进入，接入医学大模型的健康问答与报告解读：
- 支持文字问答，也可以上传体检报告、化验单照片（JPG / PNG / HEIC）、PDF 或 Markdown / TXT 文档；文字版 PDF 自动提取文字，扫描版自动转成图片交给视觉模型
- 助手回复采用流式输出（边生成边显示），并支持 Markdown 渲染：标题、加粗、列表、表格、引用和代码块都会排版显示
- 模型先识别报告里的关键指标，再解释异常项目、常见可能原因，并给出建议就诊科室、可能需要复查的项目和生活方式建议
- 对话只保存在本机本次会话；支持「新对话」清空、停止生成、失败重试；右侧可展开「接口设置」更换接口地址 / 模型 / API Key 并测试连接
- 首次打开已预置默认医学大模型接入信息，换机器安装后无需重新填写即可使用；也可改成自己的接口 / Key
- 隐私：上传的报告图片/PDF 与问题会发送到医学大模型接口用于分析；请先遮住身份证号、手机号等敏感信息
- AI 健康参考不替代医生诊断；遇到胸痛、呼吸困难等急症请立即就医
- CLI 验证：`--health-test`；带报告图片或 PDF：`--health-test-image 报告.png`

![健康小助手](docs/screenshots/health.png)

### PDF 工具
侧栏「PDF 工具」进入，顶部四个页签：

- **编辑页面**：打开 PDF，按页缩略图展示；每页可左移 / 右移 / 旋转 90° / 删除；可勾选多页「导出所选」，或追加其他 PDF 的页面后导出；支持拖入 `.pdf`
- **合并 PDF**：无需先打开单个文件，直接选择「合并 PDF」页签；可一次选择多个 PDF，或把一个 / 多个 PDF 拖进窗口（PDF 工具页拖入多个 PDF 会直接进入合并页）。列表显示每份 PDF 的页数与大小，可用上移 / 下移调整合并顺序、移除不需要的文件；可自定义输出文件名，点击「合并并导出」生成新 PDF 到 `~/Downloads/手边PDF/`（自动避免重名）。原页面尺寸、文字和图片保持不变，全部在本机处理。
- **转 Word（保持原版式）**：使用本机 `pdf2docx` 引擎（Python，安装在 `~/.shoubian_pdf_venv`，约 380MB），保留原 PDF 的标题、字号、段落位置、表格和图片，生成 `.docx` 保存到 `~/Downloads/手边PDF/`；未安装引擎时自动回退文字模式，页面内提供「安装保留版式组件」按钮（pip 安装 pdf2docx）
- **翻译（保持原版式）**：选择 90+ 目标语言，逐行提取文字并翻译后，在原 PDF 页面相同位置白底覆盖并绘制译文（自动缩小字号适配原行宽），页面尺寸、图片、线条、段落位置保持不变；不改变原 PDF 文件，译文另存为 `<原名>_<语言>.pdf`；右侧可查看进度、原文/译文预览
- CLI 验证：`--pdf-tools-test <pdf> <outdir>` 打开、旋转、保留版式导出 Word 与 PDF 并输出 `PDFTOOLS OK`（`wordMode=layout`）；`--pdf-translate-test <pdf> <target>` 验证保持版式翻译并打印 `PDFTRANSLATE OK`；`--pdf-merge-test <pdf>` 将同一 PDF 两份合并、校验页数与顺序并打印 `PDFMERGE OK`

![PDF 工具](docs/screenshots/pdf-tools.png)

![合并 PDF](docs/screenshots/pdf-merge.png)

### 截图识字（OCR）
框选屏幕或图片提取文字，完全本机 Vision 识别，不联网。

- **截屏识字**：调用系统 `screencapture -i` 框选屏幕区域，ESC 取消；也支持选择图片、拖入图片、粘贴剪贴板截图
- 识别语言：简体中文、繁體中文、English；结果可在文本框直接编辑
- 一键**复制文字**或**发送到 MD 编辑器**（新建文档并载入文字后跳转）
- 截屏前会检测「屏幕录制」权限（`CGPreflightScreenCaptureAccess`）；未授权时提示到 系统设置 → 隐私与安全性 → 屏幕录制 勾选「手边」并重启，同时提供「打开设置」按钮；也可用系统截图后「粘贴图片」
- OCR 先用 accurate + 语言纠正，若 0 结果自动用 fast 模式重试一次；`SHOUBIAN_DEBUG_OCR=1` 可打印图片尺寸与识别条数
- CLI 验证：`--ocr-test <image>`

![截图识字](docs/screenshots/ocr.png)

### 图片压缩转换
HEIC / PNG / WebP / JPG 批量互转，可调质量与尺寸。

- 支持 HEIC、PNG、WebP、JPG、TIFF、GIF 输入；输出 JPG / PNG / HEIC / WebP
- 质量滑块（JPG / HEIC / WebP）；最长边 0=原尺寸或 1920 / 1280 / 1024 / 自定义，只缩小不放大，自动应用方向
- 输出到 `~/Downloads/手边图片转换/`（可改），完成后可在访达中显示
- 实现：ImageIO 编解码 JPG/PNG/HEIC；WebP 优先 `cwebp`（`/opt/homebrew/bin` 或 `/usr/local/bin`），回退带 libwebp 的 ffmpeg
- CLI 验证：`--img-convert-test <in> <outdir> <jpeg|png|heic|webp> [maxEdge] [quality]`

![图片压缩转换](docs/screenshots/image-convert.png)

### 屏幕取色
使用系统 `NSColorSampler` 取色：点击「开始屏幕取色」后鼠标移到屏幕任意位置，单击取色（Esc 取消）。

- 显示颜色大色块、HEX（sRGB 大写）与 RGB（0–255）
- 一键「复制 HEX」「复制 RGB」；最近 18 个颜色以宫格展示，点击可重新选中
- 无需截屏权限，不改屏幕内容

![屏幕取色](docs/screenshots/color-picker.png)

### 二维码工具
- **生成二维码**：输入任意文字或链接，实时生成；纠错级别 L / M / Q / H，尺寸 256 / 512 / 1024 px；支持保存 PNG 到 `~/Downloads/手边二维码/` 与复制二维码图片
- **识别二维码**：截屏框选、选择图片、粘贴图片、拖入图片；使用 Vision `VNDetectBarcodesRequest` 本机识别；结果可复制，链接可一键打开
- CLI 验证：`--qr-test <text> <out.png>`、`--qr-scan-test <image>`

![二维码工具](docs/screenshots/qr-code.png)

### 批量重命名
- 添加文件 / 文件夹（读取其中文件）或拖入文件；按「前缀 + 原名（可查找替换）+ 序号 + 日期」生成新文件名，扩展名不变
- 可选连接符下划线 / 短横 / 无；序号起始值与 2/3/4 位；日期支持 `yyyyMMdd` / `yyyy-MM-dd` / `yyyyMMdd-HHmm`，来源为文件修改时间或今天
- 实时预览旧名 → 新名，重名或目标已存在会标红并禁止执行；执行后清空列表
- 支持**撤销上次重命名**（保留最近 8 批）
- CLI 验证：`--rename-test <dir>`（预览、执行、撤销）

![批量重命名](docs/screenshots/rename.png)

### 其他
- **首页**：2 列工具卡片网格（系统信息、系统优化、计算器、日历、健康小助手、PDF 工具、截图识字、图片压缩转换、屏幕取色、二维码工具、批量重命名、OFD 阅读、图片转 PDF、证件照、快递查询、压缩解压、视频下载、视频快剪、会议纪要、MD文档编辑器、全球货币换算）；侧栏工具列表可滚动、最近使用（本地最多 12 条）、即将推出占位、隐私说明
- 把 `.ofd` / 图片 / 视频 / 文件夹拖进窗口自动切换到对应工具
- Finder 中双击 `.ofd` 可用手边打开（已注册 UTI `local.shoubian.ofd`）
- 命令行：`手边.app/Contents/MacOS/Shoubian <文件…>` 或用 `open -a 手边.app xxx.ofd`

## 技术栈

- **应用**：SwiftUI + AppKit + PDFKit + CoreGraphics / ImageIO + CoreText（Markdown→PDF）+ Vision（人脸检测 `VNDetectFaceRectanglesRequest`、主体抠图 `VNGenerateForegroundInstanceMaskRequest`）+ CoreImage（蒙版合成）
- **系统信息**：Darwin `host_processor_info` / `host_statistics64` / `sysctl`、`IOKit.ps`（电池）、`IOKit` `IOAccelerator` / `IOBlockStorageDriver` / `AppleSmartBattery`、`FileManager`（磁盘）、CVDisplayLink（FPS）、内置 `macmon`（IOReport：CPU/GPU 频率、温度、风扇、ANE 功耗）与 `smartctl`（NVMe SMART）；`--sysinfo-test`/`--sysinfo-detail`
- **系统优化**：三级安全（安全 / 需确认 / 锁定）+ 硬编码保护路径 + 隔离区（`Quarantine/index.json` + `<uuid>/<name>`，可恢复/清空/到期自动清理）+ 新增 Homebrew / pnpm / uv / LM Studio / Adobe / Final Cut / DaVinci 扫描项；`--optimize-test` / `--optimize-quarantine-test`
- **电子书**：内置 `zlib` v0.0.19（Go CLI，MIT，`vendor/zlib/zlib` + `zlib-LICENSE.txt`），通过 `Process` 调用 `profile` / `doctor` / `login` / `search` / `download` / `logout` 的 `--json` 输出；搜索支持 `--type article`、多 `--ext`、多 `--language`、`--from-year`/`--to-year`、`--exact`、`--order`，结果用 `Codable` 解析，下载进度从 stderr 读取；`--zlib-test`
- **健康小助手**：URLSession SSE 流式 `stream:true` 解析 `choices[0].delta.content`，`HealthMarkdownView` 复用 `MDParser` 渲染；支持 JPG/PNG/HEIC/PDF（文字层/扫描页）/MD/TXT 附件；`--health-test` / `--health-test-image`
- **快递查询**：URLSession 调用快递100 公共接口（`autonumber/autoComNum` 自动识别 + `query` 查询轨迹），不依赖第三方 SDK；应用内通过 `connectionProxyDictionary` 固定直连
- **压缩解压**：内置 7-Zip 23.01 命令行 `7zz`（`vendor/7zip/7zz`，LGPL / unRAR 许可，许可证见 `vendor/7zip/License.txt`，打包时放到 `Contents/Resources/bin/7zz`）；tar 系列打包/解包调用系统 `/usr/bin/tar`（bsdtar），其余格式压缩/解压/列表调用 7zz
- **视频下载**：内置 yt-dlp 独立二进制（`vendor/ytdlp/yt-dlp` 2026.12.12，Unlicense；打包到 `Contents/Resources/bin/yt-dlp`），通过 `--print` 模板解析视频信息与进度、`after_move:filepath` 取最终文件；系统代理通过 `CFNetworkCopySystemProxySettings` 读取；合并依赖系统 ffmpeg（`--ffmpeg-location`）。抖音额外内置免 Cookie 通道：curl 获取 `ttwid` 访客 Cookie → `/aweme/v1/web/aweme/detail/`（带 `x-tt-argus: 1`）→ 取 `video.bit_rate` 最高档 `douyinvod.com` 直链 → URLSession 直接下载（参考 gdSHAY/douyin-wm-downloader 的公开研究）
- **OFD → PDF**：`ofdconverter/` 为独立 Java 21 工程，使用 [ofdrw-converter](https://github.com/ofdrw/ofdrw) 2.3.7（默认 iText 引擎）将 OFD 转成 PDF；打包时用 `jlink` 生成精简 JRE 与依赖一起内嵌进 `.app`
- **MD文档编辑器**：自研 Markdown 解析器（`MDParser` 块级 + `MDInline` 行内，支持标题、列表、任务列表、引用、围栏代码、表格、分隔线、强调、链接、行内代码）；PDF 用 CoreGraphics + CoreText 逐行排版分页（A4 595×841 pt，页边距 52 pt，54 行左右自动换页），Word 由 `MarkdownDocx` 直接拼 OOXML（`[Content_Types].xml` / `word/document.xml` / `word/styles.xml`）再用系统 `/usr/bin/zip` 打包，无第三方依赖。
- **全球货币换算**：`CurrencyAPI` 通过 URLSession 请求 `https://open.er-api.com/v6/latest/USD`（ExchangeRate-API 免费接口，无需 Key；结果为 1 USD 兑各币种），默认强制直连，失败时读取 `CFNetworkCopySystemProxySettings` 系统代理重试；`CurrencyStore` 计算交叉汇率（金额 × 目标汇率 / 来源汇率），把 `{base, rates, updatedAt, nextUpdateAt}` 缓存到 UserDefaults（`shoubian.currency.cache.v1`），供离线使用；注意 ISO 4217 是 3 位代码，国旗 emoji 需要单独维护「货币代码 → 2 位国家代码」映射。
- **会议纪要**：`MeetingView` + `MeetingStore` + `MeetingEngine`；音频先用 `ffprobe` 读时长/音轨，再用 ffmpeg 按 5 分钟切 16 kHz 单声道 wav，调 `mlx_whisper`（不传 `--language` 即自动检测语言，或传 100 种 Whisper 语言代码）输出 SRT，合并为段落；录音用 `AVAudioRecorder` 写 AAC `.m4a`（44.1 kHz 单声道，`isMeteringEnabled` 取电平画音量条），停止后直接复用转写；翻译先调大模型（`llmTranslateText` 分段 ≤2600 字、保留段落），失败回退 `translateLines`（把段落切成 ≤360 字的句子块以适配免费接口限制）；Word 用 `MarkdownDocx.build` 生成（同一份脚本文档可直接导出）。`Info.plist` 需 `NSMicrophoneUsageDescription`。
- **视频快剪**：调用本机 ffmpeg / ffprobe（优先 `Contents/Resources/bin/`，其次 `/opt/homebrew/bin`、`/usr/local/bin`、`/usr/bin`）。去停顿把音频解成 16 kHz 单声道，每 20 ms 算 RMS dB，取第 95 / 第 5 百分位当说话 / 空白音量，相差 ≥ 15 dB 才剪（否则提示分不出停顿）；静音线 = 说话音量 − 18 dB，切点前后留保护时长，`filter_complex_script` 里用 trim/atrim + concat 一次完成；分割用 `select='gt(scene,0.35)',showinfo` 读 `pts_time`；混剪统一 scale/pad/fps + 缺音频时用 `anullsrc`，再 concat；字幕用自写 SRT 解析 + 生成 ASS（`PlayResX/Y` 取视频尺寸、字号 = 高度 × 0.045/0.06/0.078）再 `ass=...:fontsdir=...`；语音识别优先走本机 Whisper 模型（`~/.whisper_venv/bin/mlx_whisper`，模型直接传 HF 缓存快照目录，`HF_HUB_OFFLINE=1`；每段 300 秒先转 16 kHz 单声道 wav 再 `--output-format srt`，`parseSRT` 后加时间偏移合并，模型文件是符号链接要 `resolvingSymlinksInPath()` 再判断大小），不可用时退回 Apple `SFSpeechRecognizer`（zh-CN / en-US / ja-JP / ko-KR；有离线听写资源的中文、English 用 `requiresOnDeviceRecognition = true`，日/韩自动走 Apple 服务器识别；音频按 40 秒切块识别后把 `segment.timestamp` 加偏移合并成行；Apple 对静音段报 `No speech detected` 时跳过该段而不是判整条失败）；字幕翻译优先用大模型（OpenAI 兼容 `POST /v1/chat/completions`，`baseURL` 去掉末尾 `/`；模型留空时 `GET /v1/models` 取第一个；请求 `temperature 0.2`、`max_tokens 4096`、`stream false`；推理模型的 `content` 若含 `</think>` 只取标签之后；本机地址强制直连，远程走系统代理）；每 24 条 / 1400 字一批，要求逐行输出 `编号|译文`，用 `parseLLMNumberedLines` 校验编号 1…n 齐全、`map.count == n` 才算成功，否则追加提示重试一次，再不行整轮放弃、回退 Google → MyMemory（Google 429/403 整轮切 MyMemory）。字幕翻译用 Google `translate_a/single`（`sl=auto`、整批按换行拼接、行数不匹配时逐行回退），HTTP 429/403 时整轮切换 MyMemory（`api.mymemory.translated.net`，直连，按字符类型猜源语言 zh-CN/ja/ko/en），两者都失败保留原字幕；水印文字用 `drawtext`（`textfile=` 避免转义、字体指向复制的 Arial Unicode），图片用 `scale + colorchannelmixer=aa + overlay`；审片用 `ebur128=peak=true,silencedetect`、`blackdetect,freezedetect`、ffprobe 标签检查；进度通过 `-progress pipe:1` 的 `out_time_us` 换算；所有成品先写临时名再由 `uniqueURL` 确保不覆盖。
- **打包**：`build.command`（Apple 芯片）与 `build-x86_64.command`（Intel x86_64），流程均为 Swift 构建 → Gradle 拉取/构建转换器 → jlink → 组装 .app → ad-hoc 签名 → DMG

## 构建

要求：
- macOS 14+，Apple 芯片或 Intel（Intel 版构建：`./build-x86_64.command`，需要 x86_64 JDK 21）
- Xcode Command Line Tools（Swift 工具链）
- JDK 21（例如 `brew install openjdk@21`）
- 首次构建需要网络访问 Maven Central 下载 Gradle 依赖

```bash
./build.command
```

产物：`build/手边.app` 和 `~/Downloads/手边-0.28.0-arm64.dmg`（约 120 MB）。

> 若 Command Line Tools 被系统更新到 27.3 且缺少 `libSwiftUIMacros.dylib`（编译报 `plugin for module 'SwiftUIMacros' not found`），`build.command` 会自动回退使用 `MacOSX26.5.sdk`。

## 自测

```bash
"build/手边.app/Contents/MacOS/Shoubian" --selftest
```

自测内容：
1. 把 `samples/invoice.ofd` 用内置 JRE + ofdconverter 转成 PDF，校验页数
2. 用 `samples/images/` 的 4 张测试图生成 PDF（A4、自动方向、旋转、每页 2 张）
3. 驱动 `ImagesStore` 的添加图片 → 元数据/缩略图加载 → 生成 PDF 流程
4. 证件照渲染与导出：校验输出像素尺寸与 JPG 的 300 DPI 元数据
5. 可选：若 `samples/idphoto/portrait.jpg` 存在，校验人脸检测与 Vision 抠图是否成功
6. 快递查询：离线解析固定物流 JSON（轨迹排序、已签收状态识别）
7. 证件照排版：6 寸 8 张一寸渲染（1205×1795）、JPG 300 DPI 元数据、PDF 页面尺寸（289×431 pt）校验；任意规格自动排版网格校验（美国签证 1×2、日本 2×3、越南 2×2）并渲染导出
8. 压缩解压：压缩并解压 ZIP / 7Z / TAR.GZ（校验文件内容一致、条目列表）、加密 ZIP 密码解压
9. 视频下载：离线校验信息解析（标题/平台/时长）与进度解析（42.3% → 0.423）；抖音详情 JSON 解析（标题/作者/时长/清晰度档位）；确认 yt-dlp 组件存在
10. MD文档编辑器：离线校验块级/行内解析与 HTML 输出（标题、表格、粗体、行内代码）；生成 `.docx` 并解包校验 `word/document.xml` 含标题、粗体与表格；渲染 A4 PDF 校验页数与可提取文字
11. 全球货币换算：离线校验汇率 JSON 解析、100 USD → CNY 换算、交换方向后的反向汇率与汇率行格式
12. 视频快剪：离线校验停顿检测规则（合成 20 ms 音量帧，含 2 秒 / 1 秒 / 0.3 秒三段空白），确认精炼档保留约 7.0 秒、稳健档不剪 0.3 秒短停顿、切口落在空白范围内；同时校验 SRT 解析 / 往返生成 / ASS 字幕样式与对白行、Google 翻译响应解析、源语言判断（中/英/日/韩）、翻译目标映射，以及大模型译文编号解析（多行齐全、缺行判失败）
13. 会议纪要：离线校验 Markdown/DOCX 导出（会议标题、原文段、译文段都写入 `word/document.xml`）、语言目录数量（识别 100+ / 翻译 90+）与长文本分块

> 仓库**不包含真实电子发票**（`samples/invoice.ofd` 已加入 `.gitignore`，因为发票含真实公司与个人信息）。运行自测前请把你自己的任意 `.ofd` 放到 `samples/invoice.ofd`。

命令行验证证件照流水线（输出一张蓝底一寸 JPG 到 `/tmp`）：

```bash
"build/手边.app/Contents/MacOS/Shoubian" --idphoto-preview 你的照片.jpg /tmp/idphoto.jpg
```

也可直接以证件照模式打开指定照片：`Shoubian --idphoto 照片.jpg`。

快递查询命令行验证（联网）：

```bash
"build/手边.app/Contents/MacOS/Shoubian" --parcel-query SF1234567890123   # 打印快递公司 / 状态 / 轨迹数
"build/手边.app/Contents/MacOS/Shoubian" --parcel-demo                      # 用本地演示数据打开界面（不联网）
```

视频下载命令行验证（联网，需系统代理可用）：

```bash
"build/手边.app/Contents/MacOS/Shoubian" --video-test "https://www.youtube.com/watch?v=…" /tmp/video-out
"build/手边.app/Contents/MacOS/Shoubian" --video-demo                       # 用演示数据打开视频下载页（不联网）
```

Markdown 导出命令行验证：

```bash
"build/手边.app/Contents/MacOS/Shoubian" --md-export 文档.md /tmp/文档.pdf     # A4 PDF
"build/手边.app/Contents/MacOS/Shoubian" --md-export 文档.md /tmp/文档.docx    # Word .docx
"build/手边.app/Contents/MacOS/Shoubian" --markdown-demo                        # 打开 MD 编辑器示例文档（不联网）
```

货币换算命令行验证（联网）：

```bash
"build/手边.app/Contents/MacOS/Shoubian" --currency-test   # 拉取实时汇率并打印 USD/CNY、USD/NZD
"build/手边.app/Contents/MacOS/Shoubian" --currency-open   # 直接打开货币换算页（使用实时/缓存牌价）
"build/手边.app/Contents/MacOS/Shoubian" --currency-demo   # 用本地演示牌价打开（不联网）
```

视频快剪命令行验证（需要本机 ffmpeg）：

```bash
"build/手边.app/Contents/MacOS/Shoubian" --cut-filter 输入.mp4 /tmp/输出.mp4 精炼   # 去停顿
"build/手边.app/Contents/MacOS/Shoubian" --cut-split 输入.mp4 /tmp/分割目录 30|shot # 分割（按秒 / 按镜头）
"build/手边.app/Contents/MacOS/Shoubian" --cut-convert 输入.mp4 /tmp/输出.mp4 mp4   # mp4 / m4a / mp3
"build/手边.app/Contents/MacOS/Shoubian" --cut-montage 素材文件夹 15 random /tmp/输出 # 混剪（顺序 sequence / 乱序 random，加 --mute 静音）
"build/手边.app/Contents/MacOS/Shoubian" --cut-review 输入.mp4                      # 审片
"build/手边.app/Contents/MacOS/Shoubian" --cut-fix 输入.mp4 /tmp/已调音量.mp4        # 调到 -16 LUFS
"build/手边.app/Contents/MacOS/Shoubian" --cut-open 输入.mp4                        # 打开视频快剪并载入文件
"build/手边.app/Contents/MacOS/Shoubian" --cut-subtitle 输入.mp4 字幕.srt /tmp/字幕.mp4 中  # 烧录字幕（小 / 中 / 大）
"build/手边.app/Contents/MacOS/Shoubian" --cut-watermark 输入.mp4 /tmp/水印.mp4 "@手边" 右下 白   # 文字水印
"build/手边.app/Contents/MacOS/Shoubian" --cut-watermark-image 输入.mp4 logo.png /tmp/水印.mp4 右上 # 图片水印
"build/手边.app/Contents/MacOS/Shoubian" --cut-asr 输入.mp4 中文   # 用 Whisper 模型识别视频语音（中文 / English / 日本語 / 한국어）
"build/手边.app/Contents/MacOS/Shoubian" --whisper-install   # 一键安装 Whisper 环境（建 ~/.whisper_venv + 下载模型）
"build/手边.app/Contents/MacOS/Shoubian" --cut-llm 字幕.srt /tmp/译.srt 中文   # 用大模型翻译（默认本机 Strata，也可设 SHOUBIAN_LLM_URL / _MODEL / _KEY）
"build/手边.app/Contents/MacOS/Shoubian" --cut-translate 字幕.srt /tmp/译.srt English   # 字幕翻译（中文 / English / 日本語 / 한국어，联网）
```

会议纪要命令行验证：

```bash
"build/手边.app/Contents/MacOS/Shoubian" --meeting-transcribe 录音.m4a auto /tmp/会议文字.txt   # Whisper 转写（auto 或指定语言代码如 zh/en/ja/fr）
"build/手边.app/Contents/MacOS/Shoubian" --meeting-translate /tmp/会议文字.txt /tmp/译文.txt en llm   # 大模型翻译（en/fr/de/ja/zh-CN…；最后一个参数 free 表示强制用免费接口）
"build/手边.app/Contents/MacOS/Shoubian" --meeting-docx /tmp/会议文字.txt /tmp/会议纪要.docx /tmp/译文.txt   # 导出 Word（含原文+译文）
"build/手边.app/Contents/MacOS/Shoubian" --meeting-mic-status       # 查看麦克风授权状态
"build/手边.app/Contents/MacOS/Shoubian" --meeting-record-test 4    # 实测话筒录音 4 秒并校验文件
"build/手边.app/Contents/MacOS/Shoubian" --meeting-demo             # 打开示例（不联网）
"build/手边.app/Contents/MacOS/Shoubian" --meeting-open 录音.m4a --meeting-run [--meeting-target en]   # 打开 GUI 并自动转写
"build/手边.app/Contents/MacOS/Shoubian" --meeting-live-test 10     # 实测话筒边说边转 10 秒（实时分片识别）
"build/手边.app/Contents/MacOS/Shoubian" --meeting-llm-test         # 校验会议纪要独立的大模型接口配置并测试连接
```

> 大模型翻译默认读 `shoubian.llm.*`（视频快剪右栏配置），CLI 也可用 `SHOUBIAN_LLM_URL` / `SHOUBIAN_LLM_MODEL` / `SHOUBIAN_LLM_KEY` 覆盖。

系统信息 / 系统优化 / 计算器 / 日历 / 健康小助手 / PDF / OCR 等命令行验证：

```bash
"build/手边.app/Contents/MacOS/Shoubian" --sysinfo-test                 # 系统信息：CPU/GPU/内存/磁盘/Wi-Fi/进程 + SYSINFO OK
"build/手边.app/Contents/MacOS/Shoubian" --sysinfo-detail cpu           # 直接打开系统信息 CPU 详情页（cpu/gpu/memory/disk/sensors/network）
"build/手边.app/Contents/MacOS/Shoubian" --optimize-test               # 系统优化：扫描统计（不清理）+ OPTIMIZE OK
"build/手边.app/Contents/MacOS/Shoubian" --optimize-quarantine-test    # 隔离区：移入/恢复/受保护路径拦截 + QUARANTINE OK
"build/手边.app/Contents/MacOS/Shoubian" --calculator-test             # 计算器表达式与存储
"build/手边.app/Contents/MacOS/Shoubian" --calendar-test               # 日历月历 / 农历 / ISO 周数
"build/手边.app/Contents/MacOS/Shoubian" --health-test                 # 健康小助手：医学大模型流式问答
"build/手边.app/Contents/MacOS/Shoubian" --health-test-image /tmp/health-report.md  # 带 MD/PDF/图片附件
"build/手边.app/Contents/MacOS/Shoubian" --zlib-test                 # 电子书：内置 zlib 版本 + 可用域名（已登录可加书名搜索）
"build/手边.app/Contents/MacOS/Shoubian" --pdf-tools-test 输入.pdf /tmp/out  # PDF 工具：打开/旋转/转 Word/翻译
"build/手边.app/Contents/MacOS/Shoubian" --ocr-test 图片.png           # Vision OCR
"build/手边.app/Contents/MacOS/Shoubian" --img-convert-test in.heic /tmp/out jpeg 1920 0.82  # 图片转换
"build/手边.app/Contents/MacOS/Shoubian" --qr-test "https://example.com" /tmp/qr.png  # 生成二维码
"build/手边.app/Contents/MacOS/Shoubian" --qr-scan-test /tmp/qr.png     # 识别二维码
"build/手边.app/Contents/MacOS/Shoubian" --rename-test /tmp/dir        # 批量重命名预览/执行/撤销
```

## 目录结构

```
Sources/Shoubian/
  ShoubianApp.swift       入口 / AppDelegate（命令行参数、--selftest、--tool、--sysinfo-detail 等）
  AppState.swift          AppState、工具枚举、最近使用、Store 实例
  ContentView.swift       主内容区 / 工具路由 / 拖入路由
  HomeView.swift / SidebarView.swift / Components.swift / Theme.swift / Localization.swift
  UpdateStore.swift       自动更新（GitHub Releases、SHA-256 校验、替换重启）
  OFDReaderView.swift / PDFKitView.swift、ofdconverter/（Java 21 + Gradle OFD→PDF）、build/ofd-jre
  ImageStore.swift / PDFBuilder.swift / ImagesToPDFView.swift       图片转 PDF
  IDPhotoStore.swift / IDPhotoView.swift / IDPhotoSheetView.swift   证件照与 6 寸排版
  ParcelStore.swift / ParcelView.swift                              快递查询（快递100 + 极数本源回退）
  ArchiveStore.swift / ArchiveView.swift                            压缩解压（7zz / tar）
  VideoDownloadStore.swift / VideoDownloadView.swift                视频下载（yt-dlp + 抖音通道）
  VideoCutEngine.swift / VideoCutStore.swift / VideoCutView.swift   视频快剪（去停顿/分割/混剪/字幕/水印/转换/审片）
  MeetingEngine.swift / MeetingStore.swift / MeetingView.swift      会议纪要（录音/转写/翻译/Word）
  MarkdownEngine.swift / MarkdownDocx.swift / MarkdownPDF.swift / MarkdownStore.swift / MarkdownView.swift  MD文档编辑器
  CurrencyStore.swift / CurrencyView.swift                          全球货币换算
  CalculatorStore.swift / CalculatorView.swift                      计算器
  CalendarStore.swift / CalendarView.swift                          日历（公历 + 农历）
  HealthEngine.swift / HealthStore.swift / HealthView.swift / HealthMarkdownView.swift  健康小助手（SSE 流式 + 报告解读）
  ZlibStore.swift / ZlibView.swift                                  电子书（内置 zlib CLI：登录 / 搜索 / 下载 / 额度）
  SystemInfoStore.swift / SystemInfoView.swift / SystemInfoDetailView.swift / SystemProcessSampler.swift / DisplayFPSMonitor.swift  系统信息（仪表盘 + 6 个详情页）
  SystemOptimizeStore.swift / SystemOptimizeView.swift              系统优化（三级安全 + 隔离区）
  PDFToolsStore.swift / PDFToolsView.swift                          PDF 工具（编辑页面 / 转 Word / 翻译）
  OCRStore.swift / OCRView.swift                                    截图识字
  ImageConvertStore.swift / ImageConvertView.swift                  图片压缩转换
  ColorPickerStore.swift / ColorPickerView.swift                    屏幕取色
  QRCodeStore.swift / QRCodeView.swift                              二维码工具
  RenameStore.swift / RenameView.swift                              批量重命名
  SelfTest.swift          --selftest 与各工具 CLI 验证
vendor/7zip/              内置 7zz 与 License.txt（LGPL / unRAR）
vendor/ytdlp/             内置 yt-dlp 与 LICENSE（Unlicense）
vendor/smartctl/          内置 smartctl 与 COPYING（GPL，用于磁盘 SMART）
vendor/macmon/            内置 macmon 与 LICENSE（MIT，用于 CPU 频率/温度/风扇/ANE）
vendor/zlib/              内置 zlib v0.0.19 与 LICENSE（MIT，用于 Z-Library 搜索下载）
scripts/gen-assets.swift  图标与测试图片生成脚本
samples/images/           自测用合成图片
samples/invoice.ofd       （不提交；自备真实 OFD 用于验证）
docs/screenshots/         README 截图
assets/                   应用图标
Info.plist / Package.swift / build.command / build-x86_64.command
```

## 说明与限制

- OFD 转换必须使用 ofdrw-converter 的默认 **iText 引擎**；切换 PDFBox 引擎会丢失中文文本（已在真实发票上验证）。
- iText 7 采用 AGPL 许可，`ofdrw-converter` 为 Apache-2.0。再分发本应用前请确认许可证义务（保留源码公开或购买 iText 商业许可）。
- 支持 Apple 芯片与 Intel、macOS 14+；ad-hoc 签名，首次打开可能被 Gatekeeper 拦截（右键 → 打开）。
- 证件照抠图使用 macOS Vision 主体蒙版，发丝/半透明边缘可能有轻微过渡；预览可切换背景色确认后再保存。证件照规格为标准尺寸参考，不同机构可能有额外要求（露耳、表情、着装等），请按需人工微调。
- 快递查询使用快递100 公共接口（非官方开放的免费接口，可能限流或调整）；物流数据仅供参考，请以快递公司官方结果为准。查询仅发送单号，历史记录只保存在本机。
- 压缩解压：RAR / RAR5 等格式仅支持解压（7-Zip 不支持创建 RAR）；加密压缩包密码仅用于本次解压，不保存。内置 7-Zip 23.01 遵循 LGPL 与 unRAR 许可（见 `vendor/7zip/License.txt`）；tar 系列使用系统 bsdtar。
- 视频下载：「无水印」指获取平台对外提供的原始视频流（不带平台叠加水印），个别平台/内容本身带有内置水印则无法去除；仅适用于你有权保存的公开内容，请遵守平台条款与版权。内置 yt-dlp 遵循 Unlicense（见 `vendor/ytdlp/LICENSE`）；1080p 及以上通常需要系统安装 ffmpeg 来合并音视频。
  - 抖音：应用内置免 Cookie 的详情接口通道（`ttwid` 访客 Cookie + `x-tt-argus` 请求头 + `bit_rate` 直链），短链自动直连展开；接口变更时会自动回退 yt-dlp（需浏览器 Cookie）。私密账号 / 仅好友可见的作品会被平台拦截（`filter_detail`），应用会直接显示平台给的原因，匿名无法下载。小红书：短链会保留 `xsec_token`，但部分笔记仍需 Cookie 或本身没有视频（图文笔记无法下载视频）。
  - 浏览器 Cookie 读取（Chrome / Safari 等）受 macOS 权限限制：若提示读取失败，请在 系统设置 → 隐私与安全性 → 完全磁盘访问权限 里给「手边」授权。
  - 分享短链解析依赖 `curl -L` 跟随跳转（应用内置 `/usr/bin/curl`），短链过期时会退回到原链接并提示无法解析。
- MD文档编辑器：导出 Word 时使用系统 `/usr/bin/zip` 打包 OOXML；表格按等宽列生成，单元格内边距与 Word 主题样式可能随打开的应用（Word / Pages / 预览）略有差异。PDF 固定 A4 纵向与页边距，暂不支持自定义纸张大小、页眉页脚或图片嵌入（图片按 `[图片：说明]` 文本占位）。
- 全球货币换算：牌价来自 ExchangeRate-API 免费接口，通常每日更新一次；打开页面或点击「刷新汇率」时会联网发送请求（仅请求接口，不上传本地文件），上次牌价缓存在本机，离线可继续换算。换算结果仅供参考，实际交易以银行 / 卡组织牌价为准。
- 视频快剪：依赖本机 ffmpeg（`brew install ffmpeg`）；实现去停顿、分割、混剪、字幕、水印、转 MP4 / 提取音频、审片七个工序，其余（加壳、运镜、整理、觅音、机位、补录 / 去口误）在后续版本加入。音频解码为 16 kHz 单声道做停顿分析，成品画面用 libx264 veryfast crf 20–21 重新编码（1080p 长视频会比源文件慢，属正常）。处理时请保持窗口打开，可随时点「停止」。字幕的「视频转字幕」读取当前加载的视频（不是麦克风，只识别第一条视频）：优先用本机 Whisper 模型（需要 `~/.whisper_venv/bin/mlx_whisper` 与 HuggingFace 缓存的 `mlx-community/whisper-large-v3-turbo`，界面会显示模型是否就绪；1 小时视频大约要几分钟，5 分钟一段一段识别），模型不可用时退回 Apple 语音识别（`NSSpeechRecognitionUsageDescription`，首次使用需在系统弹窗点「允许」；中文 / English 本机离线，日本語 / 한국어 走 Apple 在线识别，需联网；Apple 对没人声的片段会报 No speech detected，程序会跳过该段继续）；识别失败时弹窗会给出分段诊断（切音频失败 / Whisper 出错 / 空字幕各几段），详细日志在 `~/Library/Logs/Shoubian-whisper.log`（含加载文件路径、语言、每段耗时与错误）。没有 Whisper 环境时：右栏「语音识别模型」→「一键安装 Whisper 环境」（需要本机有 uv 或 python3，仅 Apple 芯片 Mac；联网下载约 1.6 GB，优先用 hf-mirror，失败再试官方源；日志实时显示在右栏，可停止）。不安装也能用 Apple 语音识别（中文 / English 离线，日本語 / 한국어 需联网）。也可以在文本框直接编辑或导入自己的 SRT，不需要识别权限。「翻译字幕」优先走「大模型翻译」（右栏可开关、改接口地址 / 模型 / API Key，保存在本机 UserDefaults；兼容 OpenAI 接口，默认 `http://127.0.0.1:18500/v1` 并自动读取本机 Strata 的 api_key，也可填 DeepSeek / Ollama / LM Studio 等）：整批 24 条翻译、编号行数对不上会重试一次，失败自动回退免费翻译（Google 翻译被限流 429 时改用 MyMemory），都连不上时保留原字幕并提示；国内网络使用远程接口时可能需要先打开系统代理。
- 系统信息：全部读取本机接口（`host_processor_info` / `host_statistics64` / IOKit / sysctl），不联网；GPU 利用率来自 IOAccelerator，FPS 由 CVDisplayLink 统计，CPU 频率/温度/风扇与 ANE 功耗读取内置 macmon（MIT），磁盘 SMART 读取内置 smartctl（GPL）；不同 macOS 版本或虚拟机可能没有部分数据。进程级 GPU 占用需额外系统权限，未显示。
- 系统优化：所有清理都会先移入 `~/Library/Application Support/Shoubian/Quarantine`（默认 48 小时，可选 24 小时 / 48 小时 / 7 天 / 30 天），隔离期间仍占用磁盘空间；清空隔离区或到期后才真正释放。锁定路径（系统文件、SSH/GPG、Keychain、iCloud Drive、Mail/Messages、Photos、.git、.env、Docker.raw 等）永不移动；清理前会再次校验受保护路径与符号链接。请在清理前关闭正在运行的 Xcode 构建、下载或模型任务。
- 电子书：通过内置 zlib 命令行访问 Z-Library，搜索和下载都需要自己的 Z-Library 账号；登录会话保存在 `~/.config/zlib`，密码只在登录时传给 CLI、不保存在手边。搜索与下载依赖网络和 Z-Library 可用域名，镜像可能变化；下载文件保存在本机所选目录，内容仅供个人学习，请遵守版权规定。
- 健康小助手：会把本次上传的报告/图片/PDF 与问题发送到所配置的医学大模型接口；对话仅保存在本次会话。默认接入信息已随包预置（`Resources/health-defaults.json` 未入库），也可在右侧改为自己的接口 / Key；请先遮挡身份证号、手机号等敏感信息。AI 结果仅供参考，不替代医生诊断，急症请立即就医。
- 系统信息中的项目文件名/进程名可能包含空格或中文，复制报告时已是纯文本；macOS 权限不足时部分进程/网络字段会显示「—」。
- 暂未添加开源许可证（默认保留所有权利）。

