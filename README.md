# 手边

macOS 常用工具合集（原生 SwiftUI，Apple 芯片，macOS 14+）。首批工具：**OFD 阅读 / 打印**、**图片转 PDF**。所有文件只在本机处理，不上传服务器。

![首页](docs/screenshots/home.png)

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

### 其他
- 首页：工具卡片、最近使用（本地最多 12 条）、即将推出占位、隐私说明
- 把 `.ofd` / 图片 / 文件夹拖进窗口自动切换到对应工具
- Finder 中双击 `.ofd` 可用手边打开（已注册 UTI `local.shoubian.ofd`）
- 命令行：`手边.app/Contents/MacOS/Shoubian <文件…>` 或用 `open -a 手边.app xxx.ofd`

## 技术栈

- **应用**：SwiftUI + AppKit + PDFKit + CoreGraphics / ImageIO（Swift Package，`swift build -c release`）
- **OFD → PDF**：`ofdconverter/` 为独立 Java 21 工程，使用 [ofdrw-converter](https://github.com/ofdrw/ofdrw) 2.3.7（默认 iText 引擎）将 OFD 转成 PDF；打包时用 `jlink` 生成精简 JRE 与依赖一起内嵌进 `.app`
- **打包**：`build.command`（Swift 构建 → Gradle 拉取/构建转换器 → jlink → 组装 .app → ad-hoc 签名 → DMG）

## 构建

要求：
- macOS 14+，Apple 芯片
- Xcode Command Line Tools（Swift 工具链）
- JDK 21（例如 `brew install openjdk@21`）
- 首次构建需要网络访问 Maven Central 下载 Gradle 依赖

```bash
./build.command
```

产物：`build/手边.app` 和 `~/Downloads/手边-0.1.0-arm64.dmg`（约 78 MB）。

## 自测

```bash
"build/手边.app/Contents/MacOS/Shoubian" --selftest
```

自测内容：
1. 把 `samples/invoice.ofd` 用内置 JRE + ofdconverter 转成 PDF，校验页数
2. 用 `samples/images/` 的 4 张测试图生成 PDF（A4、自动方向、旋转、每页 2 张）
3. 驱动 `ImagesStore` 的添加图片 → 元数据/缩略图加载 → 生成 PDF 流程

> 仓库**不包含真实电子发票**（`samples/invoice.ofd` 已加入 `.gitignore`，因为发票含真实公司与个人信息）。运行自测前请把你自己的任意 `.ofd` 放到 `samples/invoice.ofd`。

## 目录结构

```
Sources/Shoubian/
  ShoubianApp.swift      入口 / AppDelegate（openURLs、--selftest、命令行文件参数）
  AppState.swift         AppState、OFDStore、OFDConverter、最近使用
  ImageStore.swift       图片列表状态、元数据/缩略图加载、生成队列
  PDFBuilder.swift       CoreGraphics 图片→PDF（页面尺寸/方向/适配/边距/每页张数/旋转）
  HomeView.swift         首页
  SidebarView.swift      侧边栏
  OFDReaderView.swift    OFD 阅读页
  PDFKitView.swift       PDFView 封装 + 缩放/旋转/翻页/打印控制
  ImagesToPDFView.swift  图片转 PDF 页
  Components.swift / Theme.swift
  SelfTest.swift         --selftest
ofdconverter/            Java 21 + Gradle：OFD→PDF 转换器（local.shoubian.OfdConvert）
scripts/gen-assets.swift 图标与测试图片生成脚本
samples/images/          自测用合成图片
samples/invoice.ofd      （不提交；自备真实 OFD 用于验证）
docs/screenshots/        README 截图（OFD 页为界面设计稿）
assets/                  应用图标
Info.plist / Package.swift / build.command
使用说明.txt
```

## 说明与限制

- OFD 转换必须使用 ofdrw-converter 的默认 **iText 引擎**；切换 PDFBox 引擎会丢失中文文本（已在真实发票上验证）。
- iText 7 采用 AGPL 许可，`ofdrw-converter` 为 Apache-2.0。再分发本应用前请确认许可证义务（保留源码公开或购买 iText 商业许可）。
- 仅支持 Apple 芯片、macOS 14+；ad-hoc 签名，首次打开可能被 Gatekeeper 拦截（右键 → 打开）。
- 暂未添加开源许可证（默认保留所有权利）。
