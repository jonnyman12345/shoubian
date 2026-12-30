import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Theme.sidebarTop, Theme.sidebarBottom], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 0) {
                brand
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        sectionLabel("工具")
                        navItem(.home, title: "全部工具", icon: "square.grid.2x2")
                        navItem(.systemInfo, title: "系统信息", icon: "cpu")
                        navItem(.systemOptimize, title: "系统优化", icon: "sparkles")
                        navItem(.calculator, title: "计算器", icon: "plus.forwardslash.minus")
                        navItem(.calendar, title: "日历", icon: "calendar")
                        navItem(.health, title: "健康小助手", icon: "cross.case.fill")
                        navItem(.ebook, title: "电子书", icon: "book.closed")
                        navItem(.pdfTools, title: "PDF 工具", icon: "doc.on.doc")
                        navItem(.ocr, title: "截图识字", icon: "viewfinder")
                        navItem(.imageConvert, title: "图片压缩转换", icon: "photo.stack")
                        navItem(.colorPicker, title: "屏幕取色", icon: "eyedropper")
                        navItem(.qrCode, title: "二维码工具", icon: "qrcode")
                        navItem(.rename, title: "批量重命名", icon: "pencil")
                        navItem(.ofd, title: "OFD 阅读", icon: "doc.text")
                        navItem(.images, title: "图片转 PDF", icon: "photo.on.rectangle")
                        navItem(.idphoto, title: "证件照", icon: "person.crop.rectangle")
                        navItem(.parcel, title: "快递查询", icon: "shippingbox")
                        navItem(.wifi, title: "Wi-Fi 排查", icon: "wifi")
                        navItem(.archive, title: "压缩解压", icon: "archivebox")
                        navItem(.video, title: "视频下载", icon: "arrow.down.circle")
                        navItem(.videoCut, title: "视频快剪", icon: "scissors")
                        navItem(.meeting, title: "会议纪要", icon: "mic.fill")
                        navItem(.markdown, title: "MD文档编辑器", icon: "doc.richtext")
                        navItem(.currency, title: "货币换算", icon: "dollarsign.circle")

                        sectionLabel("最近打开")
                        if app.recents.isEmpty {
                            Text("暂无记录")
                                .font(.system(size: 11))
                                .foregroundColor(Color(hex: 0xB0B0B6))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                        } else {
                            ForEach(app.recents.prefix(4)) { r in
                                recentRow(r)
                            }
                        }
                        Spacer(minLength: 8)
                    }
                }
                .scrollIndicators(.automatic)

                Rectangle().fill(Color(hex: 0xE4E4E8)).frame(height: 1).padding(.horizontal, 4)
                Button {
                    app.showAbout = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "gearshape").font(.system(size: 12.5))
                        Text("设置").font(.system(size: 11.5))
                        if app.update.available != nil {
                            Circle().fill(Color(hex: 0xFF9500)).frame(width: 6, height: 6)
                                .help("有新版本可用")
                        }
                        Spacer()
                        Text("v\(app.version)").font(.system(size: 11))
                    }
                    .foregroundColor(Theme.faint)
                    .padding(.horizontal, 10)
                    .padding(.top, 10)
                    .padding(.bottom, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: 228)
    }

    private var brand: some View {
        HStack(spacing: 10) {
            Text(app.language == .en ? "S" : "手")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .frame(width: 30, height: 30)
                .background(
                    LinearGradient(colors: [Color(hex: 0x3B9CFF), Color(hex: 0x0A6BD6)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .shadow(color: Theme.accent.opacity(0.28), radius: 5, x: 0, y: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text("手边").font(.system(size: 14, weight: .bold))
                Text("常用工具合集").font(.system(size: 10.5)).foregroundColor(Theme.faint)
            }
            Spacer()
        }
        .padding(.horizontal, 6)
        .padding(.top, 44)
        .padding(.bottom, 6)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(LocalizedStringKey(text))
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundColor(Color(hex: 0x9A9AA0))
            .padding(.leading, 10)
            .padding(.top, 14)
            .padding(.bottom, 6)
    }

    private func navItem(_ tool: Tool, title: String, icon: String) -> some View {
        let active = app.tool == tool
        return Button {
            app.tool = tool
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .regular))
                    .frame(width: 18)
                Text(LocalizedStringKey(title))
                    .font(.system(size: 13, weight: active ? .medium : .regular))
                Spacer()
            }
            .foregroundColor(active ? Color.white : Color(hex: 0x2C2C2E))
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        active
                        ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x0B7BEA), Color(hex: 0x006AD8)],
                                                       startPoint: .top, endPoint: .bottom))
                        : AnyShapeStyle(Color.clear)
                    )
            )
            .shadow(color: active ? Theme.accent.opacity(0.28) : Color.clear, radius: 3, x: 0, y: 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .padding(.bottom, 1)
    }

    private func recentDotColor(_ tool: String) -> Color {
        switch tool {
        case "ofd": return Color(hex: 0x3F8CFF)
        case "idphoto": return Color(hex: 0x7C5CFF)
        case "parcel": return Color(hex: 0xE8840B)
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
        case "pdfTools": return Color(hex: 0x4F5BD5)
        case "ocr": return Color(hex: 0xE07A1F)
        case "imageConvert": return Color(hex: 0x159957)
        case "colorPicker": return Color(hex: 0xE11D48)
        case "qrCode": return Color(hex: 0x334155)
        case "rename": return Color(hex: 0xB45309)
        default: return Color(hex: 0x34A853)
        }
    }

    private func recentRow(_ r: RecentItem) -> some View {
        Button {
            app.openRecent(r)
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(recentDotColor(r.tool))
                    .frame(width: 6, height: 6)
                Text(r.name)
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: 0x48484A))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(r.path)
    }
}
