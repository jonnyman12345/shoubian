import SwiftUI
import AppKit

struct VideoDownloadView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var store: VideoDownloadStore
    @FocusState private var urlFocused: Bool
    @State private var showSuccess = false
    @State private var successURL: URL?
    @State private var successMessage = ""

    var body: some View {
        VStack(spacing: 0) {
            topbar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: 0) {
                leftArea
                Rectangle().fill(Color(hex: 0xEDEDF0)).frame(width: 1)
                rightRail
            }
        }
        .background(Color.white)
        .onAppear { urlFocused = true }
        .onChange(of: store.lastOutputURL) { _, url in
            guard let url else { return }
            successURL = url
            let size = ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value) ?? 0
            successMessage = "\(url.lastPathComponent) · \(formatBytes(size))"
            showSuccess = true
            app.addRecent(path: url.path, name: url.lastPathComponent, tool: "video",
                          detail: "\(store.quality.rawValue) · \(formatBytes(size))")
            if store.revealAfter {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        }
        .alert("下载完成", isPresented: $showSuccess) {
            Button("在访达中显示") {
                if let u = successURL { NSWorkspace.shared.activateFileViewerSelecting([u]) }
            }
            Button("好", role: .cancel) { }
        } message: {
            Text(successMessage)
        }
        .alert("下载失败", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { }
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    // MARK: top bar

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("视频下载").font(.system(size: 19, weight: .semibold))
            if let info = store.info {
                Text("\(info.platformName) · \(info.uploader.isEmpty ? "未知作者" : info.uploader)")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.sub)
                    .lineLimit(1)
            } else {
                Text("粘贴链接 → 解析 → 选清晰度 → 无水印保存到本机")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.sub)
            }
            Spacer()
            ChipView(icon: "lock.fill", text: "本地下载 · 请遵守版权")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    // MARK: left area

    private var leftArea: some View {
        VStack(spacing: 0) {
            urlBar
                .padding(.horizontal, 26)
                .padding(.top, 16)
                .padding(.bottom, 14)
            ScrollView {
                Group {
                    if store.isParsing {
                        loadingView
                    } else if store.info != nil {
                        infoSection
                    } else {
                        emptyState
                    }
                }
                .padding(.horizontal, 26)
                .padding(.bottom, 22)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var urlBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "link")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(urlFocused ? Color(hex: 0xE13A55) : Theme.sub)
                TextField("粘贴视频链接或分享文案：YouTube / 小红书 / 抖音…", text: $store.urlText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($urlFocused)
                    .onSubmit { store.parse() }
                if !store.urlText.isEmpty {
                    IconButton(systemName: "xmark.circle.fill", size: 12, tint: Color(hex: 0xB4B4BA), help: "清空") {
                        store.urlText = ""
                        store.clearInfo()
                    }
                }
                Button("粘贴") { pasteFromClipboard() }
                    .buttonStyle(PlainLinkButtonStyle(fontSize: 11.5))
                    .help("从剪贴板粘贴链接")
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(urlFocused ? Color(hex: 0xE13A55) : Color(hex: 0xE1E1E6),
                            lineWidth: urlFocused ? 1.5 : 1)
            )
            .shadow(color: .black.opacity(0.03), radius: 2, x: 0, y: 1)

            Button {
                store.parse()
            } label: {
                HStack(spacing: 6) {
                    if store.isParsing { ProgressView().controlSize(.small).tint(.white) }
                    Text(store.isParsing ? "解析中…" : "解析")
                }
                .frame(minWidth: 52)
            }
            .buttonStyle(PrimaryButtonStyle(height: 40, horizontal: 18, fontSize: 13))
            .disabled(store.isParsing || store.isDownloading)
        }
    }

    private func pasteFromClipboard() {
        guard let raw = NSPasteboard.general.string(forType: .string) else { return }
        // 从分享文案中提取第一个 http(s) 链接
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var candidate = trimmed
        if let r = trimmed.range(of: #"https?://[^\s]"#, options: .regularExpression) {
            candidate = String(trimmed[r])
        }
        guard !candidate.isEmpty else { return }
        store.urlText = candidate
        store.clearInfo()
        urlFocused = true
    }

    private var loadingView: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text("正在解析链接…")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 70)
    }

    private var emptyState: some View {
        VStack(spacing: 11) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 36, weight: .light))
                .foregroundColor(Color(hex: 0xE13A55))
            Text("粘贴视频链接开始下载")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Color(hex: 0x3C3C40))
            Text("直接粘贴链接或整段分享文案（自动提取并展开 v.douyin.com / xhslink.com 短链）\n支持 YouTube、小红书、抖音、TikTok、哔哩哔哩、微博、Instagram、X 等 1000+ 网站")
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x8C8C92))
                .multilineTextAlignment(.center)
                .lineSpacing(2)
            Text("下载公开可访问的视频；不支持 DRM / 付费 / 私密内容，请遵守版权与平台条款")
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0xA0A0A6))
                .multilineTextAlignment(.center)
                .padding(.top, 2)
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 50)
        .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(DashBorder(color: Color(hex: 0xE8D5D9), radius: 14))
        .padding(.top, 14)
    }

    @ViewBuilder
    private var infoSection: some View {
        if let info = store.info {
            VStack(alignment: .leading, spacing: 14) {
                infoCard(info)
                downloadStatusCard
            }
            .padding(.top, 14)
        }
    }

    private func infoCard(_ info: VideoInfo) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Color(hex: 0xF0F0F3)
                AsyncImage(url: info.thumbnail) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().scaledToFill()
                    default:
                        Image(systemName: "play.rectangle")
                            .font(.system(size: 26, weight: .light))
                            .foregroundColor(Color(hex: 0xB0B0B8))
                    }
                }
            }
            .frame(width: 176, height: 100)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color(hex: 0xE6E6EA), lineWidth: 1))

            VStack(alignment: .leading, spacing: 6) {
                Text(info.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Theme.text)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Text(info.platformName)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(Color(hex: 0xE13A55))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color(hex: 0xE13A55).opacity(0.10), in: Capsule())
                    if !info.uploader.isEmpty {
                        Text(info.uploader)
                            .font(.system(size: 11.5))
                            .foregroundColor(Color(hex: 0x6E6E73))
                            .lineLimit(1)
                    }
                    if info.duration > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "clock").font(.system(size: 9.5))
                            Text(info.durationText).font(.system(size: 11)).monospacedDigit()
                        }
                        .foregroundColor(Color(hex: 0x8C8C92))
                    }
                }
                if let web = info.webpage {
                    HStack(spacing: 5) {
                        Text(web.absoluteString)
                            .font(.system(size: 10.5))
                            .foregroundColor(Color(hex: 0x9A9AA0))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(web.absoluteString, forType: .string)
                        } label: {
                            Image(systemName: "doc.on.doc").font(.system(size: 10))
                        }
                        .buttonStyle(PlainLinkButtonStyle(fontSize: 10.5))
                        .help("复制链接")
                    }
                }
            }
            Spacer(minLength: 4)
        }
        .padding(14)
        .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 1))
    }

    @ViewBuilder
    private var downloadStatusCard: some View {
        if store.isDownloading || !store.statusText.isEmpty || store.progress > 0 {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    if store.isDownloading {
                        ProgressView().controlSize(.small)
                    }
                    Text(LocalizedStringKey(store.statusText.isEmpty ? (store.progress >= 1 ? "下载完成" : "准备下载…") : store.statusText))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color(hex: 0x3C3C40))
                    Spacer()
                    Text("\(Int((store.progress * 100).rounded()))%")
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.sub)
                        .monospacedDigit()
                }
                ProgressView(value: min(1, max(0, store.progress)))
                    .progressViewStyle(.linear)
                    .tint(Color(hex: 0xE13A55))
                Text(LF("清晰度：%@", L(store.quality.rawValue)) + (store.quality.note.isEmpty ? "" : " · " + L(store.quality.note)))
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0x9A9AA0))
                    .lineLimit(2)
            }
            .padding(14)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 1))
        }
    }

    // MARK: right rail

    private var rightRail: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("下载设置")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Color(hex: 0x86868B))
                .padding(.bottom, 12)

            field("清晰度") {
                Picker("", selection: $store.quality) {
                    ForEach(VideoDownloadQuality.allCases) { q in
                        Text(LocalizedStringKey(q.rawValue)).tag(q)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 242, alignment: .leading)
                Text(LocalizedStringKey(store.quality.note))
                    .font(.system(size: 10))
                    .foregroundColor(Color(hex: 0x8C8C92))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(1)
                    .padding(.top, 3)
            }

            field("保存到") {
                HStack(spacing: 7) {
                    Image(systemName: "folder").font(.system(size: 12.5)).foregroundColor(Theme.sub)
                    Text(store.outputDir.lastPathComponent)
                        .font(.system(size: 12))
                        .foregroundColor(Color(hex: 0x2C2C2E))
                        .lineLimit(1)
                    Spacer()
                    Button("更改…") { chooseOutputDir() }
                        .buttonStyle(PlainLinkButtonStyle(fontSize: 11.5))
                }
                .frame(width: 242)
            }

            field("网络代理（YouTube 等可能需要）") {
                Toggle("使用代理", isOn: $store.useProxy)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x4A4A50))
                TextField("如 http://127.0.0.1:7890", text: $store.proxyText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xE1E1E6), lineWidth: 1))
                    .frame(width: 242)
                    .disabled(!store.useProxy)
                    .opacity(store.useProxy ? 1 : 0.5)
                Text("默认读取系统代理，可按需修改或关闭直连")
                    .font(.system(size: 10))
                    .foregroundColor(Color(hex: 0x8C8C92))
                    .padding(.top, 2)
            }

            field("Cookie（需登录的视频）") {
                Picker("", selection: $store.cookieSource) {
                    ForEach(VideoCookieSource.allCases) { c in
                        Text(LocalizedStringKey(c.rawValue)).tag(c)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 242, alignment: .leading)
                Text("抖音需先从浏览器读取 Cookie（先在浏览器访问 douyin.com）；小红书部分笔记也需 Cookie")
                    .font(.system(size: 10))
                    .foregroundColor(Color(hex: 0x8C8C92))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(1)
                    .padding(.top, 3)
            }

            Toggle("下载后在访达中显示", isOn: $store.revealAfter)
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x4A4A50))
                .padding(.top, 2)

            Spacer(minLength: 8)

            if store.isDownloading {
                ProgressView(value: min(1, max(0, store.progress)))
                    .progressViewStyle(.linear)
                    .tint(Color(hex: 0xE13A55))
                    .frame(width: 242)
                    .padding(.bottom, 8)
                Button {
                    store.cancel()
                } label: {
                    Text("取消下载")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(GhostButtonStyle(height: 36, horizontal: 12, fontSize: 12.5))
                .frame(width: 242)
            } else {
                Button {
                    store.download()
                } label: {
                    Text("下载视频")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle(height: 38, horizontal: 12, fontSize: 13))
                .disabled(store.info == nil || store.isParsing)
                .frame(width: 242)
            }

            HStack(spacing: 5) {
                Image(systemName: "lock.fill").font(.system(size: 9.5))
                Text("内置 yt-dlp · 文件直接保存到本机")
                    .font(.system(size: 10.5))
            }
            .foregroundColor(Color(hex: 0x9A9AA0))
            .frame(width: 242, alignment: .center)
            .padding(.top, 9)
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 14)
        .frame(width: 278)
        .background(Color(hex: 0xFAFAFB))
    }

    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(LocalizedStringKey(label))
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0x86868B))
                .padding(.leading, 1)
            content()
        }
        .padding(.bottom, 12)
    }

    private func chooseOutputDir() {
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.canCreateDirectories = true
        p.allowsMultipleSelection = false
        p.title = L("选择保存位置")
        p.prompt = L("选择")
        p.directoryURL = store.outputDir
        if p.runModal() == .OK, let u = p.url {
            store.outputDir = u
        }
    }
}
