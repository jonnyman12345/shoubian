import SwiftUI
import AppKit

struct HealthPrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 38
    var horizontal: CGFloat = 16
    var fontSize: CGFloat = 13
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: fontSize, weight: .medium))
            .foregroundColor(.white.opacity(enabled ? 1 : 0.75))
            .padding(.horizontal, horizontal)
            .frame(height: height)
            .background(
                LinearGradient(colors: [Color(hex: 0x2BC48A), Color(hex: 0x0E9F6E)],
                               startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .shadow(color: Color(hex: 0x0E9F6E).opacity(0.22), radius: 6, x: 0, y: 3)
            .opacity(enabled ? (configuration.isPressed ? 0.85 : 1) : 0.5)
            .contentShape(Rectangle())
    }
}

struct HealthView: View {
    @ObservedObject var store: HealthStore
    @State private var dropTargeted = false

    static let quickQuestions: [String] = [
        "体检报告里的箭头怎么看？",
        "血常规哪些指标最需要关注？",
        "肝功能异常要复查什么？",
        "尿酸偏高平时注意什么？",
        "最近总乏力，需要查什么？"
    ]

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
    }

    // MARK: - Top bar

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("健康小助手").font(.system(size: 19, weight: .semibold))
            Text("医学大模型 · 体检报告与化验单解读").font(.system(size: 12)).foregroundColor(Theme.sub)
            Spacer()
            ChipView(icon: "cross.case.fill", text: "AI 健康参考")
            Button("新对话") { store.reset() }
                .buttonStyle(GhostButtonStyle(height: 28, horizontal: 11, fontSize: 11.5))
                .disabled(store.messages.isEmpty && !store.isSending)
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    // MARK: - Left chat column

    private var leftArea: some View {
        VStack(spacing: 0) {
            if store.messages.isEmpty {
                emptyState
            } else {
                messageList
            }
            if let err = store.attachmentError, !err.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill").font(.system(size: 11))
                    Text(err).font(.system(size: 11))
                    Spacer()
                }
                .foregroundColor(Color(hex: 0xC0392B))
                .padding(.horizontal, 24)
                .padding(.bottom, 6)
            }
            if !store.pending.isEmpty || store.isPreparing {
                pendingBar
            }
            if let err = store.errorMessage {
                errorBanner(err)
            }
            composer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0xFBFBFC))
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            loadDropped(providers)
        }
    }

    private var emptyState: some View {
        ScrollView {
            VStack(spacing: 15) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [Color(hex: 0x34D399), Color(hex: 0x059669)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 66, height: 66)
                        .shadow(color: Color(hex: 0x0E9F6E).opacity(0.25), radius: 12, x: 0, y: 6)
                    Image(systemName: "cross.case.fill")
                        .font(.system(size: 27, weight: .medium))
                        .foregroundColor(.white)
                }
                .padding(.top, 8)

                Text("读懂体检报告，先问健康小助手")
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundColor(Color(hex: 0x1D1D1F))
                Text("上传体检报告、化验单照片、PDF 或 MD 文档，也可以直接描述症状。\n医学大模型会帮你梳理异常指标、可能原因和下一步建议。")
                    .font(.system(size: 12.5))
                    .foregroundColor(Color(hex: 0x6E6E73))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button {
                        store.chooseFiles()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.up.doc.fill").font(.system(size: 12))
                            Text("上传体检报告 / 图片")
                        }
                    }
                    .buttonStyle(HealthPrimaryButtonStyle(height: 40, horizontal: 18, fontSize: 13))
                    .disabled(store.isPreparing)

                    if store.isPreparing {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("正在读取报告…").font(.system(size: 11.5)).foregroundColor(Theme.sub)
                        }
                    }
                }
                .padding(.top, 2)

                HStack(spacing: 14) {
                    featureBadge(icon: "photo.on.rectangle", text: "JPG / PNG / HEIC")
                    featureBadge(icon: "doc.text", text: "PDF / MD 报告")
                    featureBadge(icon: "lock.fill", text: "对话只存本机")
                }
                .padding(.top, 2)

                VStack(alignment: .leading, spacing: 8) {
                    Text("试试这样问").font(.system(size: 11.5, weight: .semibold)).foregroundColor(Color(hex: 0x6E6E73))
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 8) {
                        ForEach(Array(Self.quickQuestions.prefix(4)), id: \.self) { q in
                            Button {
                                store.input = q
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: "sparkles").font(.system(size: 10.5)).foregroundColor(Color(hex: 0x0E9F6E))
                                    Text(LocalizedStringKey(q))
                                        .font(.system(size: 11.5))
                                        .foregroundColor(Color(hex: 0x3A3A3C))
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                    Image(systemName: "arrow.up.left").font(.system(size: 9.5)).foregroundColor(Color(hex: 0xB0B0B6))
                                }
                                .padding(.horizontal, 11)
                                .frame(height: 36)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color(hex: 0xE7E7EC), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: 500)
                .padding(.top, 10)

                Text("AI 健康参考，不替代医生诊断；如遇胸痛、呼吸困难等急症请立即就医或拨打急救电话。")
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0x9A9AA0))
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 28)
            .padding(.top, 26)
            .padding(.bottom, 24)
        }
    }

    private func featureBadge(icon: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 10))
            Text(LocalizedStringKey(text)).font(.system(size: 10.5))
        }
        .foregroundColor(Color(hex: 0x7C7C84))
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 18) {
                    ForEach(store.messages) { msg in
                        HealthMessageRow(message: msg)
                    }
                    if store.isSending && store.messages.last?.role != .assistant {
                        typingRow
                    }
                    Color.clear.frame(height: 1).id("health-bottom")
                }
                .padding(.horizontal, 26)
                .padding(.top, 20)
                .padding(.bottom, 14)
            }
            .onChange(of: store.messages.count) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("health-bottom", anchor: .bottom)
                }
            }
            .onChange(of: store.isSending) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("health-bottom", anchor: .bottom)
                }
            }
            .onChange(of: store.streamRevision) { _, _ in
                withAnimation(.easeOut(duration: 0.08)) {
                    proxy.scrollTo("health-bottom", anchor: .bottom)
                }
            }
        }
    }

    private var typingRow: some View {
        HStack(alignment: .top, spacing: 10) {
            assistantAvatar
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("正在阅读报告、分析指标…（医学模型思考约需 10–40 秒）")
                    .font(.system(size: 12.5))
                    .foregroundColor(Color(hex: 0x6E6E73))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE5E5EA), lineWidth: 1))
            Spacer(minLength: 40)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private let assistantAvatar: some View = ZStack {
        Circle()
            .fill(LinearGradient(colors: [Color(hex: 0x34D399), Color(hex: 0x059669)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 28, height: 28)
        Image(systemName: "cross.case.fill")
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.white)
    }

    private func errorBanner(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5))
            Text(text)
                .font(.system(size: 11.5))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button("重试") { store.retryLast() }
                .buttonStyle(GhostButtonStyle(height: 25, horizontal: 8, fontSize: 10.5))
            Button("关闭") { store.errorMessage = nil }
                .buttonStyle(.plain)
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x9A9AA0))
        }
        .foregroundColor(Color(hex: 0xB42318))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(hex: 0xFFF3F2), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color(hex: 0xF5C7C2), lineWidth: 1))
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
    }

    private var pendingBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if store.isPreparing {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("正在读取报告…").font(.system(size: 11))
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 46)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color(hex: 0xE5E5EA), lineWidth: 1))
                }
                ForEach(store.pending) { att in
                    HStack(spacing: 7) {
                        HealthThumb(attachment: att, size: 34, dark: false)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(att.name)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(Color(hex: 0x2C2C2E))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: 150, alignment: .leading)
                            Text(att.pageInfo)
                                .font(.system(size: 9.5))
                                .foregroundColor(Color(hex: 0x8A8A90))
                                .lineLimit(1)
                        }
                        Button {
                            store.removePending(id: att.id)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 13))
                                .foregroundColor(Color(hex: 0xA0A0A6))
                        }
                        .buttonStyle(.plain)
                        .help("移除附件")
                    }
                    .padding(.leading, 7)
                    .padding(.trailing, 8)
                    .frame(height: 46)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color(hex: 0xE5E5EA), lineWidth: 1))
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 6)
        }
        .background(Color(hex: 0xF5F5F7))
    }

    private var composer: some View {
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 9) {
                Button {
                    store.chooseFiles()
                } label: {
                    Image(systemName: "paperclip")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color(hex: 0x0E9F6E))
                        .frame(width: 36, height: 36)
                        .background(Color(hex: 0xEAF8F2), in: Circle())
                        .overlay(Circle().stroke(Color(hex: 0xCDEBDF), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(store.isSending || store.isPreparing)
                .help("添加体检报告或图片")

                TextField("描述症状，或上传报告后提问…", text: $store.input, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .lineLimit(1...4)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 10)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE1E1E6), lineWidth: 1))
                    .onSubmit { store.send() }

                if store.isSending {
                    Button("停止") { store.cancel() }
                        .buttonStyle(GhostButtonStyle(height: 36, horizontal: 11, fontSize: 11.5))
                } else {
                    Button {
                        store.send()
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .background(
                                LinearGradient(colors: [Color(hex: 0x2BC48A), Color(hex: 0x0E9F6E)],
                                               startPoint: .top, endPoint: .bottom),
                                in: Circle()
                            )
                            .opacity(canSend ? 1 : 0.5)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSend)
                    .keyboardShortcut(.return, modifiers: [.command])
                    .help("发送（⌘↩）")
                }
            }
            Text("AI 生成内容仅供参考，不能替代医生诊断；如遇胸痛、呼吸困难等急症请立即就医或拨打急救电话。")
                .font(.system(size: 10))
                .foregroundColor(Color(hex: 0xA0A0A6))
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 9)
        .background(Color(hex: 0xF7F7F9))
    }

    private var canSend: Bool {
        !store.isSending && !store.isPreparing &&
        (!store.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !store.pending.isEmpty)
    }

    private func loadDropped(_ providers: [NSItemProvider]) -> Bool {
        let group = DispatchGroup()
        var slots = [URL?](repeating: nil, count: providers.count)
        let lock = NSLock()
        for (idx, p) in providers.enumerated() {
            group.enter()
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                if let url {
                    lock.lock(); slots[idx] = url; lock.unlock()
                }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            let urls = slots.compactMap { $0 }
            store.addFiles(urls: urls)
        }
        return true
    }

    // MARK: - Right rail

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                modelCard
                uploadCard
                quickCard
                privacyCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
        .frame(width: 292)
        .background(Color(hex: 0xFAFAFB))
    }

    private var modelCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Circle().fill(Color(hex: 0x12B76A)).frame(width: 7, height: 7)
                Text("医学大模型").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x3D3D42))
                Spacer()
                Text(store.model)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(Color(hex: 0x0E9F6E))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color(hex: 0xEAF8F2), in: Capsule())
                    .lineLimit(1)
            }
            Text("支持文字与图片问答，可上传体检报告、化验单照片、PDF 或 MD 文档做初步解读。")
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0x7C7C84))
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("API Key").font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90))
                Spacer()
                Text(store.apiKey.isEmpty ? "未配置" : "已配置")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(store.apiKey.isEmpty ? Color(hex: 0xC0392B) : Color(hex: 0x0E9F6E))
            }
            Rectangle().fill(Color(hex: 0xEDEDF0)).frame(height: 1)
            DisclosureGroup(isExpanded: $store.showSettings) {
                settingsFields
                    .padding(.top, 8)
            } label: {
                Text("接口设置").font(.system(size: 11.5, weight: .medium)).foregroundColor(Color(hex: 0x55555A))
            }
            .accentColor(Color(hex: 0x0E9F6E))
        }
        .padding(13)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xE7E7EC), lineWidth: 1))
    }

    private var settingsFields: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("接口地址").font(.system(size: 10.5)).foregroundColor(Color(hex: 0x8A8A90))
            TextField("http://…/v1", text: $store.baseURL)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 10.5))
            Text("模型").font(.system(size: 10.5)).foregroundColor(Color(hex: 0x8A8A90))
            TextField("Yixue01", text: $store.model)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 10.5))
            Text("API Key").font(.system(size: 10.5)).foregroundColor(Color(hex: 0x8A8A90))
            SecureField("sk-…", text: $store.apiKey)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 10.5))
            HStack(spacing: 6) {
                Button("保存设置") { store.saveSettings() }
                    .buttonStyle(GhostButtonStyle(height: 26, horizontal: 8, fontSize: 10.5))
                Button(store.isTesting ? "测试中…" : "测试连接") { store.testConnection() }
                    .buttonStyle(GhostButtonStyle(height: 26, horizontal: 8, fontSize: 10.5))
                    .disabled(store.isTesting)
            }
            if !store.testMessage.isEmpty {
                Text(store.testMessage)
                    .font(.system(size: 10))
                    .foregroundColor(store.testMessage.hasPrefix("✓") ? Color(hex: 0x0E9F6E) : (store.testMessage.hasPrefix("✗") ? Color(hex: 0xC0392B) : Color(hex: 0x8A8A90)))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var uploadCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("体检报告 / 化验单").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x3D3D42))
            VStack(spacing: 6) {
                Image(systemName: "arrow.up.doc")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundColor(Color(hex: 0x0E9F6E))
                Text("拖入报告，或点击选择")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(Color(hex: 0x3A3A3C))
                Text("JPG · PNG · HEIC · PDF / MD，最多 6 份")
                    .font(.system(size: 10))
                    .foregroundColor(Color(hex: 0x9A9AA0))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(dropTargeted ? Color(hex: 0xE3F8EF) : Color(hex: 0xF2FBF7), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(dropTargeted ? Color(hex: 0x0E9F6E) : Color(hex: 0xBFE6D6),
                                  style: StrokeStyle(lineWidth: 1, dash: [5, 3]))
            )
            .contentShape(Rectangle())
            .onTapGesture { store.chooseFiles() }
            .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
                loadDropped(providers)
            }
            HStack(spacing: 6) {
                Button("选择文件…") { store.chooseFiles() }
                    .buttonStyle(GhostButtonStyle(height: 30, horizontal: 10, fontSize: 11))
                    .disabled(store.isPreparing)
                if store.isPreparing {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.small)
                        Text("正在读取…").font(.system(size: 10.5)).foregroundColor(Color(hex: 0x8A8A90))
                    }
                } else if !store.pending.isEmpty {
                    Text(LF("已添加 %@ 份", String(store.pending.count)))
                        .font(.system(size: 10.5))
                        .foregroundColor(Color(hex: 0x0E9F6E))
                }
                Spacer()
            }
            Text("报告照片建议拍清晰、包含参考范围；如有多页报告可一次多选。")
                .font(.system(size: 10))
                .foregroundColor(Color(hex: 0x9A9AA0))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xE7E7EC), lineWidth: 1))
    }

    private var quickCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("可以这样问").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x3D3D42))
            ForEach(Self.quickQuestions, id: \.self) { q in
                Button {
                    store.fillQuick(q)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "sparkles").font(.system(size: 10)).foregroundColor(Color(hex: 0x0E9F6E))
                        Text(LocalizedStringKey(q))
                            .font(.system(size: 11.5))
                            .foregroundColor(Color(hex: 0x3A3A3C))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: 0xF7F7F9), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(13)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xE7E7EC), lineWidth: 1))
    }

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "lock.shield").font(.system(size: 11)).foregroundColor(Color(hex: 0x0E9F6E))
                Text("隐私与安全").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x3D3D42))
            }
            Text("报告图片/PDF 与问题会发送到医学大模型接口用于分析；对话只保存在本机本次会话。请先遮住身份证号、手机号等敏感信息。")
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x7C7C84))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            Text("AI 健康参考，不替代医生诊断；急症请立即就医。")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(Color(hex: 0xC0392B))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .background(Color(hex: 0xFFFBF6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xF4E4D4), lineWidth: 1))
    }
}

// MARK: - Message row & thumbnails

struct HealthThumb: View {
    let attachment: HealthAttachment
    var size: CGFloat = 72
    var dark: Bool = false

    var body: some View {
        ZStack {
            if let data = attachment.thumbnail, let img = NSImage(data: data) {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipped()
            } else {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(dark ? Color.white.opacity(0.18) : Color(hex: 0xF1F1F4))
                Image(systemName: "doc.text.fill")
                    .font(.system(size: size * 0.32))
                    .foregroundColor(dark ? .white : Color(hex: 0x8A8A90))
            }
            if attachment.kind == .pdfText || attachment.kind == .pdfImages || attachment.kind == .text {
                VStack {
                    HStack {
                        Spacer()
                        Text(attachment.kind == .text ? "MD" : "PDF")
                            .font(.system(size: 7.5, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1.5)
                            .background(attachment.kind == .text ? Color(hex: 0x0E9F6E) : Color(hex: 0xD9534F), in: RoundedRectangle(cornerRadius: 3))
                            .padding(3)
                    }
                    Spacer()
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
            .stroke(dark ? Color.white.opacity(0.28) : Color(hex: 0xE3E3E8), lineWidth: 1))
    }
}

struct HealthMessageRow: View {
    let message: HealthMessage

    var body: some View {
        if message.role == .user {
            userRow
        } else {
            assistantRow
        }
    }

    private var userRow: some View {
        HStack(alignment: .bottom, spacing: 0) {
            Spacer(minLength: 56)
            VStack(alignment: .trailing, spacing: 6) {
                if !message.attachments.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(message.attachments) { att in
                            VStack(spacing: 3) {
                                HealthThumb(attachment: att, size: 70, dark: true)
                                Text(att.name)
                                    .font(.system(size: 9))
                                    .foregroundColor(Color.white.opacity(0.85))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .frame(width: 70)
                            }
                        }
                    }
                }
                if !message.text.isEmpty {
                    Text(message.text)
                        .font(.system(size: 13.5))
                        .foregroundColor(.white)
                        .lineSpacing(4)
                        .textSelection(.enabled)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(
                            LinearGradient(colors: [Color(hex: 0x19A974), Color(hex: 0x0E9F6E)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                        )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var assistantRow: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: 0x34D399), Color(hex: 0x059669)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 28, height: 28)
                Image(systemName: "cross.case.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
            }
            VStack(alignment: .leading, spacing: 0) {
                HealthMarkdownView(markdown: message.text)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 12)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Color(hex: 0xE5E5EA), lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.025), radius: 6, x: 0, y: 2)
            }
            Spacer(minLength: 40)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
