import SwiftUI
import AppKit

struct ChipView: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 10.5, weight: .medium))
            Text(LocalizedStringKey(text)).font(.system(size: 11.5))
        }
        .foregroundColor(Color(hex: 0x55555A))
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(Color(hex: 0xF4F4F6), in: Capsule())
        .overlay(Capsule().stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
    }
}

struct DashBorder: View {
    var color: Color = Color(hex: 0xD6D6DD)
    var radius: CGFloat = 8
    var dash: [CGFloat] = [4, 3]

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(color, style: StrokeStyle(lineWidth: 1, dash: dash))
    }
}

struct AboutView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 14) {
            Text(app.language == .en ? "S" : "手")
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .frame(width: 54, height: 54)
                .background(
                    LinearGradient(colors: [Color(hex: 0x3B9CFF), Color(hex: 0x0A6BD6)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                )
            Text("手边").font(.system(size: 20, weight: .bold))
            Text(LF("版本 %@ · 常用工具合集", app.version)).font(.system(size: 12)).foregroundColor(Theme.sub)
            Rectangle().fill(Color(hex: 0xEDEDF0)).frame(height: 1).padding(.horizontal, 20)
            VStack(alignment: .leading, spacing: 6) {
                Text("语言").font(.system(size: 12.5, weight: .medium)).foregroundColor(Color(hex: 0x3D3D42))
                Picker("", selection: Binding(get: { app.language }, set: { app.setLanguage($0); dismiss() })) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(LocalizedStringKey(lang.title)).tag(lang)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(maxWidth: .infinity)
                Text("切换后手边会自动重新打开").font(.system(size: 10.5)).foregroundColor(Theme.faint)
            }
            .padding(.horizontal, 6)
            .padding(.top, 6)
            Text(app.language == .en
                 ? "System Info · System Optimize · Calculator · Calendar · Health Assistant · E-Books · PDF Tools · OCR · Image Convert · Color Picker · QR Code · Batch Rename · OFD · Images to PDF · ID Photo · Parcel · Archive · Video Download · Video Cut · Meeting Minutes · Markdown · Currency\nFiles stay local; parcel lookup sends only the tracking number to Kuaidi100; currency and translation use the network; video tools call local ffmpeg; the Health Assistant sends uploaded reports and questions to the medical model API; the E-Books tool talks to Z-Library via the bundled zlib CLI and requires your own account."
                 : "系统信息 · 系统优化 · 计算器 · 日历 · 健康小助手 · 电子书 · PDF 工具 · 截图识字 · 图片压缩转换 · 屏幕取色 · 二维码工具 · 批量重命名 · OFD 阅读 / 打印 · 图片转 PDF · 证件照 · 快递查询 · 压缩解压 · 视频下载 · 视频快剪 · 会议纪要 · MD文档编辑器 · 货币换算\n文件只在本机处理；快递查询仅将单号发送至快递100；货币换算会联网获取实时汇率；视频快剪调用本机 ffmpeg；健康小助手会把上传的报告和问题发送到医学大模型接口；电子书通过内置 zlib 命令行访问 Z-Library，需要登录自己的账号。")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.top, 4)
            Rectangle().fill(Color(hex: 0xEDEDF0)).frame(height: 1).padding(.horizontal, 12)
            updateSection
            Button("好") { dismiss() }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 8)
        }
        .padding(30)
        .frame(width: 380)
        .background(Color.white)
    }

    private var updateSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("更新").font(.system(size: 12.5, weight: .medium)).foregroundColor(Color(hex: 0x3D3D42))
                Spacer()
                Text("v\(app.version)").font(.system(size: 11)).foregroundColor(Theme.faint)
            }
            if let info = app.update.available {
                Text(LF("发现新版本 %@", "v\(info.version)"))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(Theme.accent)
                if !info.notes.isEmpty {
                    ScrollView {
                        Text(info.notes)
                            .font(.system(size: 10.5))
                            .foregroundColor(Theme.sub)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(height: 64)
                    .padding(6)
                    .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                if app.update.downloading {
                    ProgressView(value: app.update.progress, total: 1)
                        .progressViewStyle(.linear)
                        .frame(maxWidth: .infinity)
                    Text(LF("正在下载 %@", "\(Int(app.update.progress * 100))%"))
                        .font(.system(size: 10.5))
                        .foregroundColor(Theme.sub)
                } else {
                    Button("下载并安装") { app.update.installAvailable() }
                        .buttonStyle(PrimaryButtonStyle(height: 28, horizontal: 12, fontSize: 12))
                }
            } else if app.update.checking {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini).scaleEffect(0.7)
                    Text("正在检查更新…").font(.system(size: 11.5)).foregroundColor(Theme.sub)
                }
            } else {
                Button("检查更新") { app.update.check() }
                    .buttonStyle(GhostButtonStyle(height: 26, horizontal: 10, fontSize: 11.5))
            }
            if !app.update.statusMessage.isEmpty {
                Text(app.update.statusMessage).font(.system(size: 10.5)).foregroundColor(Theme.sub)
            }
            if !app.update.errorMessage.isEmpty {
                Text(app.update.errorMessage)
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0xC0392B))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Toggle("启动时自动检查更新", isOn: Binding(get: { app.update.autoCheck }, set: { app.update.autoCheck = $0 }))
                .font(.system(size: 11.5))
                .toggleStyle(.switch)
                .controlSize(.mini)
            Button("在浏览器打开下载页") {
                if let u = URL(string: "https://github.com/jonnyman12345/shoubian/releases/latest") {
                    NSWorkspace.shared.open(u)
                }
            }
            .buttonStyle(PlainLinkButtonStyle(fontSize: 11))
        }
        .padding(.horizontal, 6)
        .padding(.top, 2)
    }
}


struct UpdatePromptView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 26))
                    .foregroundColor(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("发现新版本").font(.system(size: 15, weight: .semibold))
                    if let info = app.update.available {
                        Text(LF("手边 %@ 已发布", "v\(info.version)"))
                            .font(.system(size: 11.5))
                            .foregroundColor(Theme.sub)
                    }
                }
                Spacer()
            }
            if let info = app.update.available, !info.notes.isEmpty {
                ScrollView {
                    Text(info.notes)
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.sub)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 180)
                .padding(10)
                .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xECECEF), lineWidth: 1))
            }
            if app.update.downloading {
                ProgressView(value: app.update.progress, total: 1)
                    .progressViewStyle(.linear)
                Text(LF("正在下载 %@", "\(Int(app.update.progress * 100))%"))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.sub)
            }
            if !app.update.errorMessage.isEmpty {
                Text(app.update.errorMessage)
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0xC0392B))
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("稍后") { dismiss() }
                    .buttonStyle(GhostButtonStyle(height: 32, horizontal: 14, fontSize: 12.5))
                    .disabled(app.update.downloading)
                Spacer()
                Button("下载并安装") { app.update.installAvailable() }
                    .buttonStyle(PrimaryButtonStyle(height: 32, horizontal: 14, fontSize: 12.5))
                    .disabled(app.update.downloading)
            }
        }
        .padding(24)
        .frame(width: 430)
        .background(Color.white)
    }
}
