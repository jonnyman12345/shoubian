import SwiftUI

struct MeetingView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var store: MeetingStore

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
        .onChange(of: store.lastDocxURL) { _, url in
            guard let url else { return }
            app.addRecent(path: url.path, name: url.lastPathComponent, tool: "meeting", detail: L("Word"))
        }
        .alert("提示", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { }
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    // MARK: - Top bar

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("会议纪要").font(.system(size: 19, weight: .semibold))
            Text("录音文件或话筒直录 → 文字 → 多语言翻译 → 导出 Word")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
                .lineLimit(1)
            Spacer()
            ChipView(icon: "lock.fill", text: "本地转写 · 录音不上传")
            Button(LocalizedStringKey("导入录音…")) { store.chooseAudio() }
                .buttonStyle(GhostButtonStyle(height: 30, horizontal: 12, fontSize: 12))
                .disabled(store.isBusy || store.isRecording)
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    // MARK: - Left

    private var leftArea: some View {
        VStack(spacing: 0) {
            recorderCard
                .padding(.horizontal, 22)
                .padding(.top, 16)
                .padding(.bottom, 12)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            transcriptHeader
            editorPane
                .padding(.horizontal, 22)
                .padding(.bottom, 10)
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var recorderCard: some View {
        HStack(spacing: 14) {
            Button {
                if store.isRecording { store.stopRecording() } else { store.startRecording() }
            } label: {
                ZStack {
                    if store.isRecording {
                        Circle().stroke(Color(hex: 0xE5484D).opacity(0.22), lineWidth: 6).frame(width: 70, height: 70)
                    }
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: store.isRecording
                                    ? [Color(hex: 0xF0565B), Color(hex: 0xD93A40)]
                                    : [Color(hex: 0x4CA2FF), Color(hex: 0x0B6FE0)],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                        .frame(width: 56, height: 56)
                        .shadow(color: (store.isRecording ? Color(hex: 0xD93A40) : Color(hex: 0x0B6FE0)).opacity(0.28), radius: 8, x: 0, y: 4)
                    Image(systemName: store.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundColor(.white)
                }
                .frame(width: 70, height: 70)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(store.isBusy)
            .help(L(store.isRecording ? "停止录音并自动转写" : "点击开始话筒录音"))

            VStack(alignment: .leading, spacing: 4) {
                Text(recorderTitle)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                Text(LocalizedStringKey(recorderSubtitle))
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.sub)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if store.isRecording {
                HStack(alignment: .center, spacing: 3) {
                    ForEach(Array(store.levels.suffix(24).enumerated()), id: \.offset) { _, lv in
                        Capsule()
                            .fill(Color(hex: 0xE5484D).opacity(0.8))
                            .frame(width: 3, height: 5 + CGFloat(lv) * 24)
                            .animation(.easeOut(duration: 0.1), value: lv)
                    }
                }
                .frame(width: 86, height: 32, alignment: .trailing)
                Button(LocalizedStringKey("停止录音")) { store.stopRecording() }
                    .buttonStyle(PrimaryButtonStyle(height: 30, horizontal: 12, fontSize: 12))
            } else {
                Button(LocalizedStringKey(store.isBusy ? "处理中…" : "开始录音")) { store.startRecording() }
                    .buttonStyle(PrimaryButtonStyle(height: 30, horizontal: 12, fontSize: 12))
                    .disabled(store.isBusy)
                Button(LocalizedStringKey("导入录音…")) { store.chooseAudio() }
                    .buttonStyle(GhostButtonStyle(height: 30, horizontal: 11, fontSize: 12))
                    .disabled(store.isBusy)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 86)
        .background(Color(hex: 0xF8FAFD), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE6EAF0), lineWidth: 1))
    }

    private var recorderTitle: String {
        if store.isRecording { return LF("正在录音 %@", MeetingStore.timeText(store.recordSeconds)) }
        if !store.sourceName.isEmpty { return LF("已载入：%@", store.sourceName) }
        return L("点击话筒开始录音，或导入会议录音文件")
    }

    private var recorderSubtitle: String {
        if store.isRecording { return L("边说边转写；选好「翻译为」后同步实时翻译") }
        return L("支持 MP3 / M4A / WAV / AAC / FLAC / OGG / MP4 等音视频文件")
    }

    private var transcriptHeader: some View {
        HStack(spacing: 8) {
            tabPill(.original, title: "原文")
            tabPill(.translation, title: "译文")
            if store.hasTranslation {
                Text(store.target.displayName)
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0x7C7C84))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color(hex: 0xF2F2F5), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
            Spacer()
            Text(LF("%@ 字", String(store.currentCharCount)))
                .font(.system(size: 11))
                .foregroundColor(Theme.faint)
            Button(LocalizedStringKey("复制")) { copyCurrentText() }
                .buttonStyle(GhostButtonStyle(height: 26, horizontal: 9, fontSize: 11))
                .disabled(store.currentText.isEmpty)
        }
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private func tabPill(_ mode: MeetingEngine.Mode, title: String) -> some View {
        let active = store.tab == mode
        return Button {
            store.tab = mode
        } label: {
            Text(LocalizedStringKey(title))
                .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                .foregroundColor(active ? .white : Color(hex: 0x3A3A3E))
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(
                    active
                        ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x3B9CFF), Color(hex: 0x0A6BD6)], startPoint: .top, endPoint: .bottom))
                        : AnyShapeStyle(Color(hex: 0xF3F3F5)),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(active ? Color.clear : Color(hex: 0xE1E1E5), lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var editorPane: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: Binding(
                get: { store.tab == .original ? store.transcript : store.translation },
                set: { newValue in
                    if store.tab == .original { store.transcript = newValue } else { store.translation = newValue }
                }
            ))
            .font(.system(size: 13.5))
            .lineSpacing(4)
            .scrollContentBackground(.hidden)
            .padding(10)
            .background(Color(hex: 0xFBFBFD), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xE6E6EA), lineWidth: 1))

            if store.currentText.isEmpty {
                Text(editorPlaceholder)
                    .font(.system(size: 12.5))
                    .foregroundColor(Color(hex: 0xA0A0A6))
                    .padding(.horizontal, 22)
                    .padding(.vertical, 22)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var editorPlaceholder: String {
        if store.tab == .original {
            return L("转写出的文字会显示在这里。\n点击左上角话筒开始录音，或导入已有的会议录音文件；停止后会自动转写成文字。")
        }
        return L("还没有译文。\n在右侧「翻译为」选择目标语言，然后点「翻译全文」。")
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if store.isBusy {
                if store.isRecording {
                    ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 150)
                } else {
                    ProgressView(value: min(max(store.progress, 0), 1))
                        .progressViewStyle(.linear)
                        .frame(width: 150)
                }
                Text(store.statusText.isEmpty ? L("正在处理…") : store.statusText)
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.sub)
                    .lineLimit(1)
                Spacer()
                Button(LocalizedStringKey("停止")) { store.cancelWork() }
                    .buttonStyle(GhostButtonStyle(height: 24, horizontal: 10, fontSize: 11))
            } else {
                Text(store.statusText.isEmpty ? L("就绪：导入录音文件，或点击话筒开始录音") : store.statusText)
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.sub)
                    .lineLimit(1)
                Spacer()
                Button(LocalizedStringKey("导出 Word 文档…")) { store.exportWord() }
                    .buttonStyle(GhostButtonStyle(height: 26, horizontal: 10, fontSize: 11.5))
                    .disabled(store.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, 22)
        .frame(height: 42)
        .background(Color(hex: 0xFAFAFB))
        .overlay(Rectangle().fill(Theme.hairline).frame(height: 1), alignment: .top)
    }

    // MARK: - Right rail

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                languageSection
                divider
                whisperSection
                divider
                translateSection
                divider
                exportSection
                divider
                llmSection
                divider
                notesSection
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 20)
        }
        .frame(width: 286)
        .background(Theme.railBG)
    }

    private var divider: some View {
        Rectangle().fill(Color(hex: 0xEDEDF0)).frame(height: 1)
    }

    private func railTitle(_ s: String) -> some View {
        Text(LocalizedStringKey(s))
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundColor(Color(hex: 0x6E6E73))
    }

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            railTitle("识别语言")
            Picker("", selection: $store.languageID) {
                Section(header: Text("常用语言")) {
                    ForEach(MeetingLanguage.common) { l in
                        Text(l.displayName).tag(l.id)
                    }
                }
                Section(header: Text("更多语言（Whisper）")) {
                    ForEach(MeetingLanguage.more) { l in
                        Text(l.displayName).tag(l.id)
                    }
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
            .disabled(store.isBusy || store.isRecording)
            Text(LocalizedStringKey("Whisper 支持 90+ 种语言。不确定说话语言时选「自动检测」，中英或多种语言混说也能识别。"))
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x9A9AA0))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var whisperSection: some View {
        let ready = store.hasWhisper
        return VStack(alignment: .leading, spacing: 7) {
            railTitle("语音识别模型")
            HStack(alignment: .top, spacing: 6) {
                Circle().fill(ready ? Theme.green : Color(hex: 0xC08A00))
                    .frame(width: 6, height: 6)
                    .padding(.top, 4)
                Text(ready ? VideoCutEngine.whisperStatusText() : L("未安装 Whisper 环境：会议纪要需要它来本地转写"))
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0x3D3D42))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !ready {
                Text(LocalizedStringKey("一键安装会创建 ~/.whisper_venv、装 mlx-whisper 并下载 whisper-large-v3-turbo（约 1.6 GB，需联网，仅 Apple 芯片 Mac）。"))
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0x9A9AA0))
                    .fixedSize(horizontal: false, vertical: true)
                if store.isInstallingWhisper {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini).scaleEffect(0.7)
                        Text(LocalizedStringKey("正在安装 Whisper 环境…")).font(.system(size: 10.5)).foregroundColor(Theme.sub)
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(store.whisperInstallLog.suffix(10).enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundColor(Color(hex: 0x8A8A90))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 110)
                    Button(LocalizedStringKey("停止安装")) { store.cancelWhisperInstall() }
                        .buttonStyle(GhostButtonStyle(height: 24, horizontal: 9, fontSize: 11))
                } else {
                    Button(LocalizedStringKey("一键安装 Whisper 环境")) { store.installWhisper() }
                        .buttonStyle(GhostButtonStyle(height: 26, horizontal: 10, fontSize: 11.5))
                        .disabled(store.isBusy)
                    if let err = store.whisperInstallError {
                        Text("✗ " + err)
                            .font(.system(size: 10.5))
                            .foregroundColor(Color(hex: 0xC0392B))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var translateSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            railTitle("翻译")
            Text(LocalizedStringKey("翻译为"))
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x8A8A90))
            Picker("", selection: $store.targetID) {
                Section(header: Text("常用语言")) {
                    ForEach(MeetingTarget.common) { t in
                        Text(t.displayName).tag(t.id)
                    }
                }
                Section(header: Text("更多语言")) {
                    ForEach(MeetingTarget.more) { t in
                        Text(t.displayName).tag(t.id)
                    }
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
            .disabled(store.isBusy || store.isRecording)

            Toggle(isOn: $store.autoTranslate) {
                Text(LocalizedStringKey("转写完成后自动翻译"))
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0x3D3D42))
            }
            .toggleStyle(.checkbox)
            .disabled(store.isBusy || store.isRecording)

            Button(LocalizedStringKey("翻译全文")) { store.startTranslate() }
                .buttonStyle(GhostButtonStyle(height: 30, horizontal: 10, fontSize: 12))
                .disabled(store.isBusy || store.isRecording || store.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.target.isNone)

            if store.hasTranslation {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 10.5)).foregroundColor(Theme.green)
                    Text(LF("已有译文 → %@ · %@ 字", store.target.displayName, String(store.translation.filter { !$0.isWhitespace }.count)))
                        .font(.system(size: 10.5))
                        .foregroundColor(Color(hex: 0x3D3D42))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                Button(LocalizedStringKey("查看译文")) { store.tab = .translation }
                    .buttonStyle(PlainLinkButtonStyle(fontSize: 11))
            }
        }
    }

    private var llmSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                railTitle("大模型接口")
                Spacer()
                Toggle("", isOn: $store.llmEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .help(L("开启后翻译优先用大模型"))
            }
            Text(LocalizedStringKey("会议纪要自己的大模型接口（OpenAI 兼容 /v1/chat/completions），与视频快剪互不影响。关闭或连不上时自动回退免费在线翻译，需要联网。"))
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x9A9AA0))
                .fixedSize(horizontal: false, vertical: true)
            if store.llmEnabled {
                llmField("接口地址", text: $store.llmBaseURL, prompt: "http://127.0.0.1:18500/v1")
                llmField("模型", text: $store.llmModel, prompt: "留空自动取第一个模型")
                llmField("API Key", text: $store.llmAPIKey, prompt: "本机可留空", secure: true)
                HStack(spacing: 8) {
                    Button(LocalizedStringKey("测试连接")) { store.testLLM() }
                        .buttonStyle(GhostButtonStyle(height: 24, horizontal: 9, fontSize: 11))
                        .disabled(store.isTestingLLM)
                    Spacer()
                    if store.isTestingLLM {
                        ProgressView().controlSize(.mini).scaleEffect(0.7)
                    }
                }
                if !store.llmTestMessage.isEmpty {
                    Text(store.llmTestMessage)
                        .font(.system(size: 10.5))
                        .foregroundColor(store.llmTestMessage.hasPrefix("✓") ? Theme.green : (store.llmTestMessage.hasPrefix("✗") ? Color(hex: 0xC0392B) : Theme.sub))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func llmField(_ title: String, text: Binding<String>, prompt: String, secure: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(LocalizedStringKey(title)).font(.system(size: 10.5)).foregroundColor(Color(hex: 0x8A8A90))
            if secure {
                SecureField(LocalizedStringKey(prompt), text: text)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
                    .controlSize(.small)
            } else {
                TextField(LocalizedStringKey(prompt), text: text)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
                    .controlSize(.small)
            }
        }
    }

    private var exportSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            railTitle("导出")
            Text(LocalizedStringKey("Word 文档（.docx）"))
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Color(hex: 0x3D3D42))
            Text(store.hasTranslation ? L("将导出：转写原文 + 译文") : L("将导出：转写原文"))
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x9A9AA0))
            Button {
                store.exportWord()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 11.5, weight: .medium))
                    Text(LocalizedStringKey("导出 Word 文档…"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle(height: 36, horizontal: 12, fontSize: 13))
            .disabled(store.isRecording || store.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .help(L("导出为 Word .docx，可用 Microsoft Word、Pages、WPS 打开编辑"))

            if let url = store.lastDocxURL {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 11)).foregroundColor(Theme.green)
                        Text(store.lastDocxName)
                            .font(.system(size: 10.5))
                            .foregroundColor(Color(hex: 0x3D3D42))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 4) {
                        Button(LocalizedStringKey("打开")) { NSWorkspace.shared.open(url) }
                            .buttonStyle(PlainLinkButtonStyle(fontSize: 11))
                        Button(LocalizedStringKey("在访达中显示")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                            .buttonStyle(PlainLinkButtonStyle(fontSize: 11))
                    }
                }
                .padding(8)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xE6E6EA), lineWidth: 1))
            }
        }
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            railTitle("说明")
            ForEach([
                "本地转写：Whisper large-v3-turbo 在本机运行，录音不会上传。",
                "话筒录音每 5 秒识别一段，一边说一边出文字；选好「翻译为」后同步出译文（首段约等 3-4 秒）。",
                "翻译：优先大模型；连不上时自动回退 Google / MyMemory 免费接口。",
                "录音保存在「下载/手边会议纪要/」，导出 Word 也默认放这里。",
                "导出的 Word 文档包含转写原文与译文，可继续编辑排版。"
            ], id: \.self) { line in
                HStack(alignment: .top, spacing: 6) {
                    Text("·").foregroundColor(Color(hex: 0xC0C0C6))
                    Text(LocalizedStringKey(line))
                        .font(.system(size: 10.5))
                        .foregroundColor(Color(hex: 0x6E6E73))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func copyCurrentText() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(store.currentText, forType: .string)
    }
}
