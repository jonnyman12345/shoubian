import SwiftUI

struct HomeView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(spacing: 0) {
            topbar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                        systemCard
                        optimizeCard
                        calculatorCard
                        calendarCard
                        healthCard
                        ebookCard
                        pdfToolsCard
                        ocrCard
                        imageConvertCard
                        colorPickerCard
                        qrCodeCard
                        renameCard
                        ofdCard
                        imagesCard
                        idphotoCard
                        parcelCard
                        wifiCard
                        archiveCard
                        videoCard
                        videoCutCard
                        markdownCard
                        meetingCard
                        currencyCard
                    }
                    recentSection
                    upcomingSection
                    privacyFooter
                }
                .padding(.horizontal, 28)
                .padding(.top, 24)
                .padding(.bottom, 8)
            }
        }
        .background(Color.white)
    }

    private var topbar: some View {
        HStack(spacing: 12) {
            Text("全部工具").font(.system(size: 19, weight: .semibold))
            Text("选一个工具开始，或直接把文件拖进窗口")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
            Spacer()
            ChipView(icon: "lock.fill", text: "本地处理 · 文件不上传")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    private var ofdCard: some View {
        ToolCard(
            title: "OFD 阅读",
            desc: "打开电子发票 / OFD 文档，分页浏览、缩放，一键打印或导出 PDF。",
            icon: "doc.text",
            iconColors: [Color(hex: 0x4CA2FF), Color(hex: 0x0B6FE0)],
            glow: Color(hex: 0x0071E3).opacity(0.10),
            dropHint: "拖入 .ofd 文件到这里",
            buttonTitle: "打开 OFD…",
            action: { app.chooseOFD() }
        )
    }

    private var imagesCard: some View {
        ToolCard(
            title: "图片转 PDF",
            desc: "选择多张图片，拖动调整顺序，合并成一个排版整齐的 PDF。",
            icon: "photo.on.rectangle",
            iconColors: [Color(hex: 0x4CC38A), Color(hex: 0x159957)],
            glow: Color(hex: 0x159957).opacity(0.11),
            dropHint: "拖入图片或文件夹",
            buttonTitle: "选择图片…",
            action: { app.chooseImages() }
        )
    }

    private var idphotoCard: some View {
        ToolCard(
            title: "证件照",
            desc: "选择正面照片，自动抠图换底，按一寸 / 二寸等标准规格裁切保存。",
            icon: "person.crop.rectangle",
            iconColors: [Color(hex: 0x9B85FF), Color(hex: 0x6B4CE6)],
            glow: Color(hex: 0x7C5CFF).opacity(0.10),
            dropHint: "拖入正面照片",
            buttonTitle: "选择照片…",
            action: { app.chooseIDPhoto() }
        )
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("最近使用")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Color(hex: 0x86868B))
                .tracking(0.4)
                .padding(.leading, 2)
            if app.recents.isEmpty {
                HStack {
                    Text("还没有最近使用的记录 —— 打开一个 OFD、生成一个 PDF 或保存一张证件照就会出现在这里。")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.faint)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 16)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 1))
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(app.recents.prefix(3).enumerated()), id: \.element.id) { idx, r in
                        recentRow(r)
                        if idx < min(3, app.recents.count) - 1 {
                            Rectangle().fill(Color(hex: 0xF1F1F4)).frame(height: 1)
                        }
                    }
                }
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 1))
            }
        }
        .padding(.top, 24)
    }

    private func recentRow(_ r: RecentItem) -> some View {
        Button {
            app.openRecent(r)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: recentIcon(r))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(recentTint(r))
                    .frame(width: 26, height: 26)
                    .background(recentSoft(r),
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(r.name)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(Color(hex: 0x2C2C2E))
                    .lineLimit(1)
                Text(LocalizedStringKey(recentToolName(r)))
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0x7C7C82))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color(hex: 0xF4F4F6), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                Spacer()
                Text("\(app.relativeTime(r.date)) · \(r.detail)")
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x8C8C92))
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Color(hex: 0xC2C2C8))
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var parcelCard: some View {
        ToolCard(
            title: "快递查询",
            desc: "输入或粘贴快递单号，自动识别快递公司，查看最新物流轨迹。",
            icon: "shippingbox",
            iconColors: [Color(hex: 0xFFC06A), Color(hex: 0xE8840B)],
            glow: Color(hex: 0xE8840B).opacity(0.10),
            dropHint: "支持 20+ 快递公司",
            buttonTitle: "查快递…",
            action: { app.tool = .parcel }
        )
    }

    private var wifiCard: some View {
        ToolCard(
            title: "Wi-Fi 排查",
            desc: "只读诊断 Wi-Fi 延迟尖峰、信道干扰与 VPN / DNS，给出优化建议与复测对比。",
            icon: "wifi",
            iconColors: [Color(hex: 0x67C7FF), Color(hex: 0x0E7FD6)],
            glow: Color(hex: 0x0E7FD6).opacity(0.10),
            dropHint: "只读诊断 · 不改配置",
            buttonTitle: "开始排查",
            action: { app.tool = .wifi }
        )
    }

    private var archiveCard: some View {
        ToolCard(
            title: "压缩解压",
            desc: "压缩成 ZIP / 7Z / TAR.GZ，或解压 RAR / 7Z / ZIP / TAR / ISO 等常见压缩包。",
            icon: "archivebox",
            iconColors: [Color(hex: 0x3FCADB), Color(hex: 0x0B8FA3)],
            glow: Color(hex: 0x0B8FA3).opacity(0.10),
            dropHint: "拖入文件或压缩包",
            buttonTitle: "打开压缩包…",
            action: { app.chooseArchive() }
        )
    }

    private var videoCard: some View {
        ToolCard(
            title: "视频下载",
            desc: "粘贴 YouTube / 小红书 / 抖音等视频链接，选择分辨率，无水印保存到本机。",
            icon: "arrow.down.circle",
            iconColors: [Color(hex: 0xFF6B81), Color(hex: 0xE13A55)],
            glow: Color(hex: 0xE13A55).opacity(0.10),
            dropHint: "支持 1000+ 网站",
            buttonTitle: "粘贴链接…",
            action: { app.tool = .video }
        )
    }

    private var meetingCard: some View {
        ToolCard(
            title: "会议纪要",
            desc: "导入会议录音或用话筒直录，自动转写成文字，支持多语言翻译并导出 Word 文档。",
            icon: "mic.fill",
            iconColors: [Color(hex: 0xF472B6), Color(hex: 0xBE185D)],
            glow: Color(hex: 0xBE185D).opacity(0.10),
            dropHint: "拖入录音文件",
            buttonTitle: "打开会议纪要",
            action: { app.tool = .meeting }
        )
    }

    private var markdownCard: some View {
        ToolCard(
            title: "MD文档编辑器",
            desc: "打开或新建 .md 文档，边写边预览，导出 PDF 或 Word（.docx）。",
            icon: "doc.richtext",
            iconColors: [Color(hex: 0x6C8CFF), Color(hex: 0x3B5BDB)],
            glow: Color(hex: 0x3B5BDB).opacity(0.10),
            dropHint: "拖入 .md 文件",
            buttonTitle: "新建文档",
            action: { app.markdown.newDocument(); app.tool = .markdown }
        )
    }

    private var videoCutCard: some View {
        ToolCard(
            title: "视频快剪",
            desc: "去停顿、按镜头或时长分割、混剪成片、转 MP4 / 提取音频，还能发前审片检查。",
            icon: "scissors",
            iconColors: [Color(hex: 0xA78BFA), Color(hex: 0x6D28D9)],
            glow: Color(hex: 0x7C3AED).opacity(0.10),
            dropHint: "拖入视频或文件夹到这里",
            buttonTitle: "打开视频快剪",
            action: { app.tool = .videoCut }
        )
    }

    private var currencyCard: some View {
        ToolCard(
            title: "全球货币换算",
            desc: "按实时外汇牌价换算 160+ 种货币，支持常用牌价表、快捷金额与离线缓存。",
            icon: "dollarsign.circle",
            iconColors: [Color(hex: 0xF2C14E), Color(hex: 0xC08A00)],
            glow: Color(hex: 0xC08A00).opacity(0.10),
            dropHint: "联网获取实时汇率",
            buttonTitle: "打开换算器",
            action: { app.tool = .currency }
        )
    }

    private var systemCard: some View {
        ToolCard(
            title: "系统信息",
            desc: "实时查看 CPU 占用、内存、磁盘与电池状态，以及芯片、系统版本、运行时间等概况。",
            icon: "cpu",
            iconColors: [Color(hex: 0x5EEAD4), Color(hex: 0x0F766E)],
            glow: Color(hex: 0x0F766E).opacity(0.10),
            dropHint: "本机读取 · 实时刷新",
            buttonTitle: "打开系统信息",
            action: { app.tool = .systemInfo }
        )
    }

    private var optimizeCard: some View {
        ToolCard(
            title: "系统优化",
            desc: "扫描 macOS 系统数据与缓存占用，按安全等级逐项清理，显示清理命令，不自动删除。",
            icon: "sparkles",
            iconColors: [Color(hex: 0xFCD34D), Color(hex: 0xD97706)],
            glow: Color(hex: 0xD97706).opacity(0.10),
            dropHint: "本机扫描 · 逐项确认",
            buttonTitle: "打开系统优化",
            action: { app.tool = .systemOptimize }
        )
    }

    private var calculatorCard: some View {
        ToolCard(
            title: "计算器",
            desc: "基础四则运算、百分比、小数与正负号，实时显示结果并保留计算历史。",
            icon: "plus.forwardslash.minus",
            iconColors: [Color(hex: 0x94A3B8), Color(hex: 0x475569)],
            glow: Color(hex: 0x475569).opacity(0.10),
            dropHint: "本机计算 · 键盘可用",
            buttonTitle: "打开计算器",
            action: { app.tool = .calculator }
        )
    }

    private var calendarCard: some View {
        ToolCard(
            title: "日历",
            desc: "月历视图，显示农历日期与常见节日，可快速切换月份、查看日期详情。",
            icon: "calendar",
            iconColors: [Color(hex: 0xFB7185), Color(hex: 0xE11D48)],
            glow: Color(hex: 0xE11D48).opacity(0.10),
            dropHint: "本机计算 · 不联网",
            buttonTitle: "打开日历",
            action: { app.tool = .calendar }
        )
    }

    private var healthCard: some View {
        ToolCard(
            title: "健康小助手",
            desc: "医学大模型问答：上传体检报告、化验单照片或 PDF，帮你梳理异常指标和下一步建议。",
            icon: "cross.case.fill",
            iconColors: [Color(hex: 0x4ADE9B), Color(hex: 0x0E9F6E)],
            glow: Color(hex: 0x0E9F6E).opacity(0.12),
            dropHint: "支持上传报告图片 / PDF",
            buttonTitle: "打开健康小助手",
            action: { app.tool = .health }
        )
    }

    private var ebookCard: some View {
        ToolCard(
            title: "电子书",
            desc: "搜索 Z-Library 电子书与文章，查看作者、年份、格式和大小，一键下载到本机。",
            icon: "book.closed.fill",
            iconColors: [Color(hex: 0xF0B27A), Color(hex: 0xC2703A)],
            glow: Color(hex: 0xC2703A).opacity(0.11),
            dropHint: "输入书名或作者搜索",
            buttonTitle: "打开电子书",
            action: { app.tool = .ebook }
        )
    }

    private var pdfToolsCard: some View {
        ToolCard(
            title: "PDF 工具",
            desc: "编辑 PDF 页面（移动 / 旋转 / 删除），多 PDF 合并，PDF 转 Word，多语言翻译并生成译文 PDF。",
            icon: "doc.on.doc",
            iconColors: [Color(hex: 0x98A7FF), Color(hex: 0x4051D6)],
            glow: Color(hex: 0x4F5BD5).opacity(0.10),
            dropHint: "拖入 .pdf 文件",
            buttonTitle: "打开 PDF 工具",
            action: { app.tool = .pdfTools }
        )
    }

    private var ocrCard: some View {
        ToolCard(
            title: "截图识字",
            desc: "框选屏幕区域或拖入图片，本机 OCR 提取中文 / 英文文字，可直接复制或发送到 MD 编辑器。",
            icon: "viewfinder",
            iconColors: [Color(hex: 0xFFC078), Color(hex: 0xE07A1F)],
            glow: Color(hex: 0xE07A1F).opacity(0.10),
            dropHint: "支持中文 / 英文识别",
            buttonTitle: "开始截图识字",
            action: { app.tool = .ocr }
        )
    }

    private var imageConvertCard: some View {
        ToolCard(
            title: "图片压缩转换",
            desc: "HEIC / PNG / WebP / JPG 批量互转，可调整最长边与压缩质量，支持批量导出。",
            icon: "photo.stack",
            iconColors: [Color(hex: 0x5AD6A8), Color(hex: 0x0F8A5F)],
            glow: Color(hex: 0x0F8A5F).opacity(0.10),
            dropHint: "拖入多张图片或文件夹",
            buttonTitle: "打开转换器",
            action: { app.tool = .imageConvert }
        )
    }

    private var colorPickerCard: some View {
        ToolCard(
            title: "屏幕取色",
            desc: "把鼠标移到屏幕任意位置取色，显示 HEX / RGB，一键复制色值，适合 UI 与设计。",
            icon: "eyedropper",
            iconColors: [Color(hex: 0xFB7185), Color(hex: 0xBE123C)],
            glow: Color(hex: 0xE11D48).opacity(0.10),
            dropHint: "系统取色器 · 屏幕任意位置",
            buttonTitle: "打开屏幕取色",
            action: { app.tool = .colorPicker }
        )
    }

    private var qrCodeCard: some View {
        ToolCard(
            title: "二维码工具",
            desc: "把文字或链接生成二维码并保存 PNG，也可截屏或选图识别二维码。",
            icon: "qrcode",
            iconColors: [Color(hex: 0x748296), Color(hex: 0x273244)],
            glow: Color(hex: 0x334155).opacity(0.10),
            dropHint: "生成 / 识别二维码",
            buttonTitle: "打开二维码工具",
            action: { app.tool = .qrCode }
        )
    }

    private var renameCard: some View {
        ToolCard(
            title: "批量重命名",
            desc: "按前缀、序号、日期和查找替换规则批量修改文件名，实时预览，支持撤销。",
            icon: "pencil",
            iconColors: [Color(hex: 0xFCC55C), Color(hex: 0xB45309)],
            glow: Color(hex: 0xB45309).opacity(0.10),
            dropHint: "拖入文件或文件夹",
            buttonTitle: "打开批量重命名",
            action: { app.tool = .rename }
        )
    }

    private func recentIcon(_ r: RecentItem) -> String {
        switch r.tool {
        case "ofd": return "doc.text"
        case "idphoto": return "person.crop.rectangle"
        case "parcel": return "shippingbox"
        case "archive": return "archivebox"
        case "video": return "arrow.down.circle"
        case "videoCut": return "scissors"
        case "markdown": return "doc.richtext"
        case "currency": return "dollarsign.circle"
        case "meeting": return "mic.fill"
        case "systemInfo": return "cpu"
        case "systemOptimize": return "sparkles"
        case "calculator": return "plus.forwardslash.minus"
        case "calendar": return "calendar"
        case "health": return "cross.case.fill"
        case "ebook": return "book.closed.fill"
        case "pdfTools": return "doc.on.doc"
        case "ocr": return "viewfinder"
        case "imageConvert": return "photo.stack"
        case "colorPicker": return "eyedropper"
        case "qrCode": return "qrcode"
        case "rename": return "pencil"
        default: return "photo.on.rectangle"
        }
    }

    private func recentTint(_ r: RecentItem) -> Color {
        switch r.tool {
        case "ofd": return Color(hex: 0x0B6FE0)
        case "idphoto": return Color(hex: 0x6B4CE6)
        case "parcel": return Color(hex: 0xD9830B)
        case "archive": return Color(hex: 0x0B8FA3)
        case "video": return Color(hex: 0xE13A55)
        case "videoCut": return Color(hex: 0x7C3AED)
        case "markdown": return Color(hex: 0x3B5BDB)
        case "currency": return Color(hex: 0xC08A00)
        case "meeting": return Color(hex: 0xBE185D)
        case "systemInfo": return Color(hex: 0x0F766E)
        case "systemOptimize": return Color(hex: 0xB45309)
        case "calculator": return Color(hex: 0x475569)
        case "calendar": return Color(hex: 0xE11D48)
        case "health": return Color(hex: 0x0E9F6E)
        case "ebook": return Color(hex: 0xC2703A)
        case "pdfTools": return Color(hex: 0x4051D6)
        case "ocr": return Color(hex: 0xE07A1F)
        case "imageConvert": return Color(hex: 0x0F8A5F)
        case "colorPicker": return Color(hex: 0xE11D48)
        case "qrCode": return Color(hex: 0x334155)
        case "rename": return Color(hex: 0xB45309)
        default: return Color(hex: 0x159957)
        }
    }

    private func recentSoft(_ r: RecentItem) -> Color {
        switch r.tool {
        case "ofd": return Color(hex: 0xEAF3FF)
        case "idphoto": return Color(hex: 0xF1ECFF)
        case "parcel": return Color(hex: 0xFFF3E3)
        case "archive": return Color(hex: 0xE6F6F9)
        case "video": return Color(hex: 0xFFE9ED)
        case "videoCut": return Color(hex: 0xF1EBFF)
        case "markdown": return Color(hex: 0xEDF0FF)
        case "currency": return Color(hex: 0xFFF6E0)
        case "meeting": return Color(hex: 0xFDEFF6)
        case "systemInfo": return Color(hex: 0xE6FFFA)
        case "systemOptimize": return Color(hex: 0xFFF4E0)
        case "calculator": return Color(hex: 0xEEF1F5)
        case "calendar": return Color(hex: 0xFFE9EE)
        case "health": return Color(hex: 0xE7F8F1)
        case "ebook": return Color(hex: 0xFFF2E3)
        case "pdfTools": return Color(hex: 0xEEF0FF)
        case "ocr": return Color(hex: 0xFFF3E3)
        case "imageConvert": return Color(hex: 0xE9F7EF)
        case "colorPicker": return Color(hex: 0xFFE9EE)
        case "qrCode": return Color(hex: 0xEEF1F5)
        case "rename": return Color(hex: 0xFFF7E6)
        default: return Color(hex: 0xE9F7EF)
        }
    }

    private func recentToolName(_ r: RecentItem) -> String {
        switch r.tool {
        case "ofd": return "OFD 阅读"
        case "idphoto": return "证件照"
        case "parcel": return "快递查询"
        case "archive": return "压缩解压"
        case "video": return "视频下载"
        case "videoCut": return "视频快剪"
        case "markdown": return "MD文档编辑器"
        case "currency": return "货币换算"
        case "meeting": return "会议纪要"
        case "systemInfo": return "系统信息"
        case "systemOptimize": return "系统优化"
        case "calculator": return "计算器"
        case "calendar": return "日历"
        case "health": return "健康小助手"
        case "ebook": return "电子书"
        case "pdfTools": return "PDF 工具"
        case "ocr": return "截图识字"
        case "imageConvert": return "图片压缩转换"
        case "colorPicker": return "屏幕取色"
        case "qrCode": return "二维码工具"
        case "rename": return "批量重命名"
        default: return "图片转 PDF"
        }
    }

    private var upcomingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("即将推出")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Color(hex: 0x86868B))
                .tracking(0.4)
                .padding(.leading, 2)
            HStack(spacing: 8) {
                ForEach(["图片压缩", "PDF 合并 / 拆分", "二维码生成", "格式转换"], id: \.self) { t in
                    Text(LocalizedStringKey(t))
                        .font(.system(size: 12))
                        .foregroundColor(Color(hex: 0x7C7C84))
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(DashBorder())
                }
                Text("更多工具陆续加入…")
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0xA5A5AB))
                    .padding(.leading, 4)
                Spacer()
            }
        }
        .padding(.top, 22)
    }

    private var privacyFooter: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock.fill").font(.system(size: 9.5))
            Text("所有文件只在本机处理，不会上传到任何服务器")
                .font(.system(size: 11))
        }
        .foregroundColor(Color(hex: 0x9A9AA0))
        .frame(maxWidth: .infinity)
        .padding(.top, 26)
        .padding(.bottom, 10)
    }
}

struct ToolCard: View {
    let title: String
    let desc: String
    let icon: String
    let iconColors: [Color]
    let glow: Color
    let dropHint: String
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .regular))
                    .foregroundColor(.white)
                    .frame(width: 42, height: 42)
                    .background(
                        LinearGradient(colors: iconColors, startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                    )
                    .shadow(color: iconColors.last?.opacity(0.25) ?? .clear, radius: 7, x: 0, y: 4)
                VStack(alignment: .leading, spacing: 4) {
                    Text(LocalizedStringKey(title)).font(.system(size: 15.5, weight: .semibold))
                    Text(LocalizedStringKey(desc))
                        .font(.system(size: 12))
                        .foregroundColor(Theme.sub)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Spacer(minLength: 8)
            Rectangle().fill(Color(hex: 0xECECEF)).frame(height: 1)
                .overlay(
                    Rectangle().fill(Color.white).frame(height: 2).mask(
                        HStack(spacing: 5) {
                            ForEach(0..<60, id: \.self) { _ in Rectangle().frame(width: 2) }
                        }
                    )
                )
            HStack(spacing: 8) {
                Image(systemName: "arrow.up.to.line.compact")
                    .font(.system(size: 11, weight: .medium))
                Text(LocalizedStringKey(dropHint)).font(.system(size: 11))
                Spacer()
                Button(LocalizedStringKey(buttonTitle), action: action)
                    .buttonStyle(PrimaryButtonStyle(height: 28, horizontal: 10, fontSize: 12))
            }
            .foregroundColor(Color(hex: 0x93939A))
            .padding(.top, 12)
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, minHeight: 198, maxHeight: 198, alignment: .topLeading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE6E6EA), lineWidth: 1)
                Circle().fill(glow).frame(width: 170, height: 170).blur(radius: 40).offset(x: 36, y: -46)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .allowsHitTesting(false)
        )
        .shadow(color: .black.opacity(0.04), radius: 2, x: 0, y: 1)
    }
}
