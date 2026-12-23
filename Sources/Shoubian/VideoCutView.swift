import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct VideoCutView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var store: VideoCutStore
    @State private var dragOver = false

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
        .onChange(of: store.lastOutputURL) { _, url in
            guard let url else { return }
            let detail = store.lastOutputDetail.isEmpty ? "视频快剪" : store.lastOutputDetail
            app.addRecent(path: url.path, name: url.lastPathComponent, tool: "videoCut", detail: detail)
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

    // MARK: top bar

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("视频快剪").font(.system(size: 19, weight: .semibold))
            Text("去停顿 · 分割 · 混剪 · 字幕 · 水印 · 转换 · 审片 —— 本地处理，素材不上传")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
                .lineLimit(1)
            Spacer()
            ChipView(icon: store.hasFFmpeg ? "lock.fill" : "exclamationmark.triangle", text: store.hasFFmpeg ? "本地处理 · 文件不上传" : "未检测到 ffmpeg")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    // MARK: left

    private var leftArea: some View {
        VStack(spacing: 0) {
            tabRow
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    dropzone
                    if store.module != .montage && !store.items.isEmpty {
                        fileList
                    }
                    moduleOptions
                    if store.module == .review && !store.reviewResults.isEmpty {
                        reviewResults
                    }
                    if !store.results.isEmpty && store.module != .review {
                        outputList
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 16)
            }
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var tabRow: some View {
        HStack(spacing: 8) {
            ForEach(CutModule.allCases) { m in
                let active = store.module == m
                Button {
                    store.selectModule(m)
                } label: {
                    HStack(spacing: 5) {
                        Text(LocalizedStringKey(m.rawValue)).font(.system(size: 12.5, weight: active ? .semibold : .regular))
                    }
                    .foregroundColor(active ? .white : Color(hex: 0x3A3A3E))
                    .padding(.horizontal, 10)
                    .frame(height: 30)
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
            Spacer()
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    private var dropzone: some View {
        Button {
            chooseFiles()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "arrow.down.to.line.compact")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Theme.accent)
                Text("拖入视频到这里，或 ")
                    .font(.system(size: 12.5))
                    .foregroundColor(Color(hex: 0x4A4A50))
                + Text("点击选择")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(Theme.accent)
                Spacer()
                if store.module == .montage {
                    Text("混剪按文件夹读取素材")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.faint)
                } else if !store.items.isEmpty {
                    Text(LF("已添加 %@ 个", String(store.items.count)))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.faint)
                }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Color(hex: 0xF7FAFF), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Theme.accent.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { dragOver = $0 }
    }

    private var fileList: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("已选文件").font(.system(size: 12, weight: .semibold))
                Text(LF("%@ 个", String(store.items.count))).font(.system(size: 11)).foregroundColor(Theme.faint)
                Spacer()
                Button("清空") {
                    store.clearItems()
                }
                .buttonStyle(PlainLinkButtonStyle(fontSize: 11.5))
            }
            VStack(spacing: 0) {
                ForEach(Array(store.items.enumerated()), id: \.element.id) { idx, item in
                    HStack(spacing: 9) {
                        Image(systemName: "film")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.accent)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text(metaText(for: item))
                                .font(.system(size: 10.5))
                                .foregroundColor(Theme.faint)
                        }
                        Spacer()
                        IconButton(systemName: "xmark", size: 10.5, tint: Color(hex: 0xA0A0A6), help: L("移除")) {
                            store.removeItem(item.id)
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 40)
                    if idx < store.items.count - 1 {
                        Rectangle().fill(Color(hex: 0xF2F2F5)).frame(height: 1).padding(.leading, 36)
                    }
                }
            }
            .background(Color(hex: 0xFBFBFC), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color(hex: 0xEAEAEE), lineWidth: 1))
        }
    }

    private func metaText(for item: CutItem) -> String {
        guard let info = item.info else { return "读取信息中…" }
        var parts: [String] = []
        if info.duration > 0 { parts.append(storeTime(info.duration)) }
        if info.hasVideo && info.width > 0 { parts.append("\(info.width)×\(info.height)") }
        if info.hasVideo && info.fps > 0 { parts.append(String(format: "%.0f fps", info.fps)) }
        if !info.hasAudio { parts.append("无声音") }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    private func storeTime(_ s: Double) -> String {
        VideoCutStore.formatDuration(s)
    }

    // MARK: module options

    @ViewBuilder
    private var moduleOptions: some View {
        switch store.module {
        case .filter: filterOptions
        case .split: splitOptions
        case .montage: montageOptions
        case .subtitle: subtitleOptions
        case .watermark: watermarkOptions
        case .convert: convertOptions
        case .review: reviewOptions
        }
    }

    private var subtitleOptions: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("字幕内容（SRT）").font(.system(size: 12, weight: .semibold))
                if store.isTranscribing {
                    ProgressView().controlSize(.mini)
                    Text(LF("识别中 %@%", String(Int(store.transcribeProgress * 100))))
                        .font(.system(size: 11)).foregroundColor(Theme.faint)
                } else if store.subtitleEntriesCount > 0 {
                    Text(LF("%@ 条", String(store.subtitleEntriesCount))).font(.system(size: 11)).foregroundColor(Theme.green)
                }
                Spacer()
                Button {
                    store.startTranscribe()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "captions.bubble").font(.system(size: 11))
                        Text("视频转字幕").font(.system(size: 11.5, weight: .medium))
                    }
                }
                .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 11.5))
                .disabled(store.items.isEmpty || store.isWorking)
                .help(L("读取当前加载的视频（只识别第一条），用本机语音识别转成 SRT，不是麦克风"))

                Button("导入 SRT…") { chooseSRT() }
                    .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 11.5))
                    .disabled(store.isWorking)
                if !store.subtitleSRT.isEmpty {
                    Button("清空") { store.subtitleSRT = "" }
                        .buttonStyle(PlainLinkButtonStyle(fontSize: 11.5))
                        .disabled(store.isWorking)
                }
            }

            // 识别语言
            HStack(spacing: 8) {
                Text("识别语言").font(.system(size: 11.5)).foregroundColor(Theme.sub)
                ForEach(CutSpeechLanguage.allCases) { lang in
                    let supported = VideoCutEngine.whisperReady || VideoCutEngine.speechAvailable(locale: lang.locale).ok
                    smallPill(lang.rawValue, active: store.speechLanguage == lang) {
                        store.speechLanguage = lang
                    }
                    .opacity(supported ? 1 : 0.4)
                    .disabled(!supported)
                    .help(supported
                          ? (VideoCutEngine.whisperReady ? "用本机 Whisper 模型识别加载视频里的\(lang.rawValue)语音（不上传）" : (lang.isOnDevice ? "识别加载视频里的\(lang.rawValue)语音（本机离线）" : "识别加载视频里的\(lang.rawValue)语音（Apple 在线识别，需联网）"))
                          : "当前系统不支持该语言的语音识别")
                }
                Spacer()
                Text("读取加载视频的声音，不是麦克风")
                    .font(.system(size: 10.5))
                    .foregroundColor(Theme.faint)
            }
            Text(LocalizedStringKey(VideoCutEngine.whisperStatusText()))
                .font(.system(size: 10))
                .foregroundColor(VideoCutEngine.whisperReady ? Theme.faint : Color(hex: 0xC08A00))
                .fixedSize(horizontal: false, vertical: true)

            // 翻译为
            HStack(spacing: 8) {
                Text("翻译为").font(.system(size: 11.5)).foregroundColor(Theme.sub)
                ForEach(CutTranslateTarget.allCases) { t in
                    smallPill(t.rawValue, active: store.translateTarget == t) {
                        store.translateTarget = t
                    }
                }
                Spacer()
                Button("翻译字幕") { store.startTranslate() }
                    .buttonStyle(GhostButtonStyle(height: 26, horizontal: 9, fontSize: 11.5))
                    .disabled(store.translateTarget == .none || store.subtitleEntriesCount == 0 || store.isWorking)
                    .help(L("把上面编辑框里的字幕翻译成所选语言（需联网）"))
            }
            TextEditor(text: $store.subtitleSRT)
                .font(.system(size: 11, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(minHeight: 150, maxHeight: 190)
                .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color(hex: 0xE6E6EA), lineWidth: 1)
                )
                .overlay(alignment: .topLeading) {
                    if store.subtitleSRT.isEmpty {
                        Text("点「视频转字幕」识别当前加载的视频，或点「导入 SRT…」/ 直接粘贴 SRT：\n\n1\n00:00:00,500 --> 00:00:02,000\n这里写字幕内容")
                            .font(.system(size: 11))
                            .foregroundColor(Color(hex: 0xA0A0A6))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 14)
                            .allowsHitTesting(false)
                    }
                }
            HStack(spacing: 8) {
                Text("字号").font(.system(size: 11.5)).foregroundColor(Theme.sub)
                ForEach(CutSubtitleSize.allCases) { s in
                    smallPill(s.rawValue, active: store.subtitleSize == s) { store.subtitleSize = s }
                }
                Spacer()
                Text("白字黑边 · 底部居中").font(.system(size: 10.5)).foregroundColor(Theme.faint)
            }
            Text("「视频转字幕」读取当前加载的视频（只识别第一条）：优先用本机 Whisper 模型（mlx_whisper，长视频也没问题），模型不可用时退回 Apple 语音识别（中文 / English 离线，日本語 / 한국어 需联网）；「翻译字幕」联网翻译为中文 / English / 日本語 / 한국어，失败会保留原字幕。")
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x9A9AA0))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(Color(hex: 0xFBFBFC), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEAEAEE), lineWidth: 1))
    }

    private var watermarkOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("水印类型").font(.system(size: 12, weight: .semibold))
                ForEach(CutWatermarkKind.allCases) { k in
                    smallPill(k.rawValue, active: store.wmKind == k) { store.wmKind = k }
                }
                Spacer()
            }
            HStack(spacing: 8) {
                if store.wmKind == .text {
                    Text("文字").font(.system(size: 11.5)).foregroundColor(Theme.sub)
                    TextField("@手边", text: $store.wmText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .padding(.horizontal, 9)
                        .frame(height: 30)
                        .background(Color(hex: 0xF4F4F6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color(hex: 0xE2E2E6), lineWidth: 1))
                } else {
                    Button(LocalizedStringKey(store.wmImage == nil ? "选择图片…" : "更换图片…")) { chooseWatermarkImage() }
                        .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 11.5))
                    if let img = store.wmImage {
                        Text(img.lastPathComponent)
                            .font(.system(size: 11.5))
                            .foregroundColor(Color(hex: 0x3D3D42))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } else {
                        Text("建议用透明底 PNG（logo / 头像）")
                            .font(.system(size: 11)).foregroundColor(Theme.faint)
                    }
                    Spacer()
                }
            }
            HStack(spacing: 8) {
                Text(LocalizedStringKey(store.wmKind == .text ? "字号" : "大小")).font(.system(size: 11.5)).foregroundColor(Theme.sub)
                ForEach(CutWatermarkSize.allCases) { s in
                    smallPill(s.rawValue, active: store.wmSize == s) { store.wmSize = s }
                }
                if store.wmKind == .text {
                    Text("颜色").font(.system(size: 11.5)).foregroundColor(Theme.sub).padding(.leading, 4)
                    smallPill("白色", active: store.wmLightText) { store.wmLightText = true }
                    smallPill("黑色", active: !store.wmLightText) { store.wmLightText = false }
                }
                Spacer()
            }
            HStack(spacing: 8) {
                Text("不透明度").font(.system(size: 11.5)).foregroundColor(Theme.sub)
                Slider(value: $store.wmOpacity, in: 0.1...1.0)
                    .frame(width: 130)
                    .controlSize(.small)
                Text("\(Int(store.wmOpacity * 100))%")
                    .font(.system(size: 11.5)).monospacedDigit()
                    .frame(width: 36, alignment: .leading)
                Spacer()
            }
            HStack(spacing: 8) {
                Text("位置").font(.system(size: 11.5)).foregroundColor(Theme.sub)
                ForEach(CutWatermarkPosition.allCases) { p in
                    smallPill(p.rawValue, active: store.wmPosition == p) { store.wmPosition = p }
                }
                Spacer()
            }
            if store.wmKind == .image {
                HStack(spacing: 8) {
                    Text("占画面宽度").font(.system(size: 11.5)).foregroundColor(Theme.sub)
                    Slider(value: $store.wmImageScale, in: 0.08...0.6)
                        .frame(width: 130)
                        .controlSize(.small)
                    Text("\(Int(store.wmImageScale * 100))%")
                        .font(.system(size: 11.5)).monospacedDigit()
                        .frame(width: 36, alignment: .leading)
                    Spacer()
                }
            }
            Text("水印压在整条视频上；文字水印自动加描边，深浅画面都能看清。原视频不动，成品另存为 原名_水印.mp4。")
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x9A9AA0))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(Color(hex: 0xFBFBFC), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEAEAEE), lineWidth: 1))
    }

    private func smallPill(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(LocalizedStringKey(title))
                .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                .foregroundColor(active ? .white : Color(hex: 0x3A3A3E))
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(active ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color(hex: 0xF3F3F5)), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(active ? Color.clear : Color(hex: 0xE1E1E5), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var filterOptions: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("剪哪一档").font(.system(size: 12, weight: .semibold))
                if store.analyzing {
                    ProgressView().controlSize(.mini)
                    Text("正在分析停顿…").font(.system(size: 11)).foregroundColor(Theme.faint)
                }
                Spacer()
            }
            HStack(alignment: .top, spacing: 10) {
                ForEach(CutFilterMode.allCases) { m in
                    let active = store.filterMode == m
                    Button {
                        store.filterMode = m
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 5) {
                                Text(LocalizedStringKey(m.rawValue)).font(.system(size: 13, weight: .semibold))
                                if active {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 11))
                                        .foregroundColor(Theme.accent)
                                }
                                Spacer()
                            }
                            Text(LocalizedStringKey(m.noteText))
                                .font(.system(size: 10.5))
                                .foregroundColor(Theme.sub)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)
                            previewLine(m)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(active ? Color(hex: 0xEAF3FF) : Color(hex: 0xFBFBFC), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(active ? Theme.accent.opacity(0.55) : Color(hex: 0xEAEAEE), lineWidth: active ? 1.4 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("根据说话音量自动定静音线，切口放在附近最安静的位置；批量处理时每个视频单独分析。")
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x9A9AA0))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func previewLine(_ m: CutFilterMode) -> some View {
        if let first = store.items.first, let a = store.analysis(for: first, mode: m) {
            if a.canCut {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(VideoCutStore.formatTime(a.duration)) → \(VideoCutStore.formatTime(a.keptDuration))")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(Color(hex: 0x1F7A45))
                    Text(LF("省 %@", VideoCutStore.formatTime(a.removedDuration)))
                        .font(.system(size: 10.5))
                        .foregroundColor(Color(hex: 0x1F7A45).opacity(0.85))
                }
                .padding(.top, 1)
            } else {
                Text(LocalizedStringKey(a.note.isEmpty ? "无需处理" : a.note))
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0xB7791F))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        } else {
            Text("等待分析")
                .font(.system(size: 10.5))
                .foregroundColor(Theme.faint)
        }
    }

    private var splitOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("分割方式").font(.system(size: 12, weight: .semibold))
            HStack(spacing: 8) {
                ForEach(CutSplitMode.allCases) { m in
                    let active = store.splitMode == m
                    Button {
                        store.splitMode = m
                    } label: {
                        Text(LocalizedStringKey(m.rawValue))
                            .font(.system(size: 12, weight: active ? .semibold : .regular))
                            .foregroundColor(active ? .white : Color(hex: 0x3A3A3E))
                            .frame(width: 78, height: 30)
                            .background(active ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color(hex: 0xF3F3F5)), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(active ? Color.clear : Color(hex: 0xE1E1E5), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            if store.splitMode == .byDuration {
                HStack(spacing: 8) {
                    Text("每段").font(.system(size: 12)).foregroundColor(Theme.sub)
                    TextField("30", text: $store.splitSeconds)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, weight: .medium))
                        .multilineTextAlignment(.center)
                        .frame(width: 56, height: 28)
                        .background(Color(hex: 0xF4F4F6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color(hex: 0xE2E2E6), lineWidth: 1))
                    Text("秒").font(.system(size: 12)).foregroundColor(Theme.sub)
                    Text("按设定时长切成等长片段").font(.system(size: 11)).foregroundColor(Theme.faint)
                    Spacer()
                }
            } else {
                Text("自动检测镜头切换处（场景变化 > 35%），没有明显切换时会提示改用按时长。")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(LF("成品为 H.264 MP4（重新编码，画质接近原片），放进「%@」文件夹。", "\(VideoCutEngine.baseName(store.items.first?.url ?? URL(fileURLWithPath: "视频")))_分割"))
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x9A9AA0))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(Color(hex: 0xFBFBFC), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEAEAEE), lineWidth: 1))
    }

    private var montageOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("素材文件夹").font(.system(size: 12, weight: .semibold))
                Spacer()
                Button(LocalizedStringKey(store.montageFolder == nil ? "选择文件夹…" : "更换…")) {
                    chooseFolder()
                }
                .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 11.5))
            }
            if let folder = store.montageFolder {
                HStack(spacing: 8) {
                    Image(systemName: "folder.fill").font(.system(size: 12)).foregroundColor(Color(hex: 0xE0A100))
                    Text(folder.lastPathComponent)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    let n = VideoCutEngine.collectVideos(in: folder).count
                    Text(LF("%@ 个视频", String(n))).font(.system(size: 11)).foregroundColor(Theme.faint)
                }
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(Color(hex: 0xFFF9E8), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xF1E2B5), lineWidth: 1))
            } else {
                Text("把素材文件夹拖进上面的框，或点「选择文件夹」。文件夹里的视频会依次/随机取片段拼起来。")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Text("成片时长").font(.system(size: 12)).foregroundColor(Theme.sub)
                TextField("15", text: $store.montageSeconds)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .multilineTextAlignment(.center)
                    .frame(width: 56, height: 28)
                    .background(Color(hex: 0xF4F4F6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color(hex: 0xE2E2E6), lineWidth: 1))
                Text("秒").font(.system(size: 12)).foregroundColor(Theme.sub)
                Spacer()
                Text(LocalizedStringKey(store.montageRandom ? "随机取片段（乱序）" : "按文件名顺序取片段"))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.faint)
            }
            Toggle(isOn: $store.montageRandom) {
                Text("乱序拼接").font(.system(size: 12)).foregroundColor(Theme.sub)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            Toggle(isOn: $store.montageMute) {
                Text("静音导出（去掉原声）").font(.system(size: 12)).foregroundColor(Theme.sub)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            Text("按第一个素材分辨率输出（最长边不超过 1920），30 fps，H.264 + AAC；素材间按各自时长顺序/随机拼接到目标时长。")
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x9A9AA0))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(Color(hex: 0xFBFBFC), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEAEAEE), lineWidth: 1))
    }

    private var convertOptions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("转成什么").font(.system(size: 12, weight: .semibold))
            HStack(alignment: .top, spacing: 10) {
                ForEach(CutConvertTarget.allCases) { t in
                    let active = store.convertTarget == t
                    Button {
                        store.convertTarget = t
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                Image(systemName: t.icon)
                                    .font(.system(size: 12))
                                    .foregroundColor(active ? Theme.accent : Color(hex: 0x8A8A90))
                                Text(LocalizedStringKey(t.rawValue)).font(.system(size: 12.5, weight: .semibold))
                                if active {
                                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11)).foregroundColor(Theme.accent)
                                }
                                Spacer()
                            }
                            Text(LocalizedStringKey(t.note))
                                .font(.system(size: 10.5))
                                .foregroundColor(Theme.sub)
                                .lineLimit(3)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(active ? Color(hex: 0xEAF3FF) : Color(hex: 0xFBFBFC), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(active ? Theme.accent.opacity(0.55) : Color(hex: 0xEAEAEE), lineWidth: active ? 1.4 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var reviewOptions: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("检查项目").font(.system(size: 12, weight: .semibold))
            ForEach([
                "声音：整体响度、峰值爆音、忽大忽小、开头结尾长时间无声",
                "画面：开头结尾黑屏 / 定格，分辨率、码率是否偏低",
                "文件：是否带着拍摄地点、平台视频编号"
            ], id: \.self) { line in
                HStack(alignment: .top, spacing: 6) {
                    Text("·").foregroundColor(Color(hex: 0x9A9AA0))
                    Text(line).font(.system(size: 11.5)).foregroundColor(Theme.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Text("全部在本机用规则检查，不调用 AI、不上传视频；发现声音偏小/偏响时可一键调到 -16 LUFS 另存。")
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x9A9AA0))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0xFBFBFC), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEAEAEE), lineWidth: 1))
    }

    // MARK: review results

    private var reviewResults: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("检查结果").font(.system(size: 12, weight: .semibold))
            ForEach(store.reviewResults) { r in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(r.name)
                            .font(.system(size: 12.5, weight: .semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Text(r.verdict)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(r.verdict == "可以发" ? Color(hex: 0x1F7A45) : Color(hex: 0xB7791F))
                            .padding(.horizontal, 8)
                            .frame(height: 22)
                            .background((r.verdict == "可以发" ? Color(hex: 0xE9F7EF) : Color(hex: 0xFFF4E0)), in: Capsule())
                    }
                    HStack(spacing: 10) {
                        if r.duration > 0 { Text(storeTime(r.duration)) }
                        if r.width > 0 { Text("\(r.width)×\(r.height)") }
                        if let l = r.loudness { Text(isEnglishUI ? String(format: "Loudness %.1f LUFS", l) : String(format: "响度 %.1f LUFS", l)) }
                    }
                    .font(.system(size: 10.5))
                    .foregroundColor(Theme.faint)

                    if r.issues.isEmpty {
                        Text("没有发现问题，可以直接发。")
                            .font(.system(size: 11.5))
                            .foregroundColor(Color(hex: 0x1F7A45))
                    } else {
                        ForEach(r.issues) { issue in
                            HStack(alignment: .top, spacing: 7) {
                                Text(issue.level)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(issue.level == "注意" ? Color(hex: 0xB7791F) : Color(hex: 0x6E6E73))
                                    .padding(.horizontal, 6)
                                    .frame(height: 18)
                                    .background((issue.level == "注意" ? Color(hex: 0xFFF4E0) : Color(hex: 0xF1F1F4)), in: Capsule())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(issue.title).font(.system(size: 11.5, weight: .medium))
                                    Text(issue.detail).font(.system(size: 10.5)).foregroundColor(Theme.sub)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    if r.canFixVolume {
                        Button {
                            store.fixVolume(for: r)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "slider.horizontal.3").font(.system(size: 11))
                                Text("调整到正常音量并另存（-16 LUFS）").font(.system(size: 11.5, weight: .medium))
                            }
                        }
                        .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 11.5))
                        .disabled(store.isWorking)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(hex: 0xFBFBFC), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color(hex: 0xEAEAEE), lineWidth: 1))
            }
        }
    }

    // MARK: outputs

    private var outputList: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(LocalizedStringKey(store.isWorking ? "已生成" : "成品")).font(.system(size: 12, weight: .semibold))
                Text(LF("%@ 个", String(store.results.count))).font(.system(size: 11)).foregroundColor(Theme.faint)
                Spacer()
                Button("在访达中显示") {
                    if let first = store.results.first {
                        NSWorkspace.shared.activateFileViewerSelecting([first])
                    }
                }
                .buttonStyle(PlainLinkButtonStyle(fontSize: 11.5))
            }
            VStack(spacing: 0) {
                ForEach(Array(store.results.prefix(6).enumerated()), id: \.element) { idx, url in
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.green)
                        Text(url.lastPathComponent)
                            .font(.system(size: 11.5))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button("打开") { NSWorkspace.shared.open(url) }
                            .buttonStyle(PlainLinkButtonStyle(fontSize: 11))
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    if idx < min(store.results.count, 6) - 1 {
                        Rectangle().fill(Color(hex: 0xF2F2F5)).frame(height: 1).padding(.leading, 32)
                    }
                }
            }
            .background(Color(hex: 0xF6FBF8), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color(hex: 0xD8EEDF), lineWidth: 1))
            if store.results.count > 6 {
                Text(LF("另外还有 %@ 个，在访达里查看全部", String(store.results.count - 6)))
                    .font(.system(size: 10.5))
                    .foregroundColor(Theme.faint)
            }
        }
    }

    // MARK: footer

    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: 10) {
                if store.isWorking {
                    ProgressView(value: store.progress, total: 1)
                        .progressViewStyle(.linear)
                        .frame(width: 120)
                    Text(LocalizedStringKey(store.statusText.isEmpty ? L("正在处理…") : store.statusText))
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.sub)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("停止") { store.cancel() }
                        .buttonStyle(GhostButtonStyle(height: 30, horizontal: 12, fontSize: 12))
                } else {
                    if !store.statusText.isEmpty {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.green)
                        Text(LocalizedStringKey(store.statusText))
                            .font(.system(size: 11.5))
                            .foregroundColor(Theme.sub)
                            .lineLimit(1)
                    } else {
                        Text(LocalizedStringKey(store.module.tagline))
                            .font(.system(size: 11.5))
                            .foregroundColor(Theme.faint)
                    }
                    Spacer()
                    Button(LocalizedStringKey(store.module.actionTitle)) { store.start() }
                        .buttonStyle(PrimaryButtonStyle(height: 32, horizontal: 16, fontSize: 12.5))
                        .disabled(!canStart)
                        .opacity(canStart ? 1 : 0.45)
                }
            }
            .padding(.horizontal, 22)
            .frame(height: 54)
        }
    }

    private var canStart: Bool {
        switch store.module {
        case .filter, .split, .convert, .review:
            return !store.items.isEmpty
        case .montage:
            return store.montageFolder != nil
        case .subtitle:
            return !store.items.isEmpty && store.subtitleEntriesCount > 0 && !store.isWorking
        case .watermark:
            let hasContent = store.wmKind == .text
                ? !store.wmText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                : store.wmImage != nil
            return !store.items.isEmpty && hasContent
        }
    }

    // MARK: right rail

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("处理说明").font(.system(size: 13, weight: .semibold))

                Text(LocalizedStringKey(store.module.tagline))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color(hex: 0x3D3D42))
                Text(LocalizedStringKey(moduleNote))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.sub)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)

                if store.module == .subtitle {
                    Rectangle().fill(Color(hex: 0xEDEDF0)).frame(height: 1)
                    whisperSetupSection
                    Rectangle().fill(Color(hex: 0xEDEDF0)).frame(height: 1)
                    llmSettingsSection
                }

                Rectangle().fill(Color(hex: 0xEDEDF0)).frame(height: 1)

                VStack(alignment: .leading, spacing: 7) {
                    Text("输出位置").font(.system(size: 11.5, weight: .semibold)).foregroundColor(Color(hex: 0x6E6E73))
                    HStack(spacing: 6) {
                        Image(systemName: "folder").font(.system(size: 10.5)).foregroundColor(Color(hex: 0x8A8A90))
                        Text("下载/视频快剪/").font(.system(size: 11)).foregroundColor(Color(hex: 0x3D3D42))
                        Spacer()
                        Button("打开") {
                            VideoCutEngine.ensureOutputDir()
                            NSWorkspace.shared.open(VideoCutEngine.outputBase)
                        }
                        .buttonStyle(PlainLinkButtonStyle(fontSize: 11))
                    }
                    Text("重名文件不会覆盖，自动加 _1、_2；原文件不动。")
                        .font(.system(size: 10.5))
                        .foregroundColor(Color(hex: 0x9A9AA0))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Rectangle().fill(Color(hex: 0xEDEDF0)).frame(height: 1)

                VStack(alignment: .leading, spacing: 6) {
                    Text("组件状态").font(.system(size: 11.5, weight: .semibold)).foregroundColor(Color(hex: 0x6E6E73))
                    HStack(spacing: 6) {
                        Circle().fill(store.hasFFmpeg ? Theme.green : Color(hex: 0xC0392B)).frame(width: 6, height: 6)
                        Text(LocalizedStringKey(store.hasFFmpeg ? "FFmpeg 已就绪（本机）" : "未检测到 ffmpeg")).font(.system(size: 11)).foregroundColor(Color(hex: 0x3D3D42))
                    }
                    if !store.hasFFmpeg {
                        Text("终端执行 brew install ffmpeg 安装后重启手边。")
                            .font(.system(size: 10.5))
                            .foregroundColor(Color(hex: 0xB7791F))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Rectangle().fill(Color(hex: 0xEDEDF0)).frame(height: 1)

                VStack(alignment: .leading, spacing: 7) {
                    Text("后续版本").font(.system(size: 11.5, weight: .semibold)).foregroundColor(Color(hex: 0x6E6E73))
                    Text("这些视频工序会陆续加入：")
                        .font(.system(size: 10.5))
                        .foregroundColor(Theme.faint)
                    ForEach(["加壳（手机外框）", "运镜（3D 推镜）", "整理（素材归类改名）", "觅音（降噪 / 人声分离）", "机位（多机位对齐）", "补录 / 去口误"], id: \.self) { item in
                        HStack(spacing: 6) {
                            Text("·").foregroundColor(Color(hex: 0xC0C0C6))
                            Text(LocalizedStringKey(item)).font(.system(size: 11)).foregroundColor(Color(hex: 0x6E6E73))
                        }
                    }
                }

                Text("视频全部在本机处理，不上传；处理时请保持手边窗口打开。")
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0x9A9AA0))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 18)
        }
        .frame(width: 270)
        .background(Color(hex: 0xFAFAFB))
    }

    private var whisperSetupSection: some View {
        let ready = VideoCutEngine.whisperReady
        return VStack(alignment: .leading, spacing: 7) {
            Text("语音识别模型").font(.system(size: 11.5, weight: .semibold)).foregroundColor(Color(hex: 0x6E6E73))
            HStack(alignment: .top, spacing: 6) {
                Circle().fill(ready ? Theme.green : Color(hex: 0xC08A00))
                    .frame(width: 6, height: 6)
                    .padding(.top, 4)
                Text(LocalizedStringKey(ready ? VideoCutEngine.whisperStatusText() : "未安装 Whisper 环境（现在会用 Apple 语音识别）"))
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0x3D3D42))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !ready {
                Text("一键安装会创建 ~/.whisper_venv、装 mlx-whisper 并下载 whisper-large-v3-turbo（约 1.6 GB，需联网，仅 Apple 芯片 Mac）。不安装也能用 Apple 语音识别（中文 / English 离线，日本語 / 한국어 需联网）。")
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0x9A9AA0))
                    .fixedSize(horizontal: false, vertical: true)
                if store.isInstallingWhisper {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini).scaleEffect(0.7)
                        Text("正在安装 Whisper 环境…").font(.system(size: 10.5)).foregroundColor(Theme.sub)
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
                    Button("停止安装") { store.cancelWhisperInstall() }
                        .buttonStyle(GhostButtonStyle(height: 24, horizontal: 9, fontSize: 11))
                } else {
                    Button("一键安装 Whisper 环境") { store.installWhisper() }
                        .buttonStyle(GhostButtonStyle(height: 26, horizontal: 10, fontSize: 11.5))
                        .disabled(store.isWorking)
                    if let err = store.whisperInstallError {
                        Text("✗ " + err)
                            .font(.system(size: 10.5))
                            .foregroundColor(Color(hex: 0xC0392B))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let last = store.whisperInstallLog.last, !last.hasPrefix("✓") {
                        Text(last)
                            .font(.system(size: 10))
                            .foregroundColor(Color(hex: 0x9A9AA0))
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var llmSettingsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("大模型翻译").font(.system(size: 11.5, weight: .semibold)).foregroundColor(Color(hex: 0x6E6E73))
                Spacer()
                Toggle("", isOn: $store.llmEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .help(L("开启后翻译字幕优先用大模型"))
            }
            Text("兼容 OpenAI 接口（/v1/chat/completions）。默认指向本机 Strata；也可填 DeepSeek、Ollama、LM Studio 等。关闭或连不上时自动回退免费翻译。")
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x9A9AA0))
                .fixedSize(horizontal: false, vertical: true)
            if store.llmEnabled {
                llmField("接口地址", text: $store.llmBaseURL, prompt: "http://127.0.0.1:18500/v1")
                llmField("模型", text: $store.llmModel, prompt: "留空自动取第一个模型")
                llmField("API Key", text: $store.llmAPIKey, prompt: "本机可留空", secure: true)
                HStack(spacing: 8) {
                    Button("测试连接") { store.testLLM() }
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

    private var moduleNote: String {
        switch store.module {
        case .filter:
            return "先用本地音量分析找出停顿，再按三档剪掉；画面和声音一起裁，段间带极短淡入淡出，避免爆音。成品名：原名_精炼.mp4。"
        case .split:
            return "按固定时长或镜头切换点切成多段，适合把长素材分给不同段落；每段重新编码成 H.264 MP4，方便直接拖进剪辑软件。"
        case .montage:
            return "读取文件夹里的视频，按目标时长自动截取片段拼接成片；乱序会随机挑选起点，静音导出会去掉原声。输出 30 fps、H.264 + AAC。"
        case .subtitle:
            return "两种用法：点「视频转字幕」读取当前加载的视频（不是麦克风）——优先用本机 Whisper 大模型（mlx_whisper，中文 / English / 日本語 / 한국어，带标点；长视频按 5 分钟分段识别）转成 SRT，没装模型时才用 Apple 语音识别；识别语言可选中文 / English / 日本語 / 한국어，选「翻译为」时自动接着翻译成中文 / English / 日本語 / 한국어（上方「大模型翻译」开启时优先用大模型整批翻译，失败自动回退免费翻译）；也可以导入或粘贴自己的 SRT，点「翻译字幕」翻译后再点「烧录字幕」压进画面，生成 原名_字幕.mp4。"
        case .watermark:
            return "给整条视频叠加文字或图片水印：位置可选四角或居中，可调字号 / 大小、颜色、不透明度；文字自动加描边，图片建议透明底 PNG。生成 原名_水印.mp4，原文件不动。"
        case .convert:
            return "把视频转成兼容性最好的 H.264 MP4，或只把声音提取成 M4A / MP3；不改变原文件。"
        case .review:
            return "发之前检查：响度、爆音、忽大忽小、头尾黑屏或定格、分辨率、码率、拍摄地点与平台编号；声音偏小/偏响可一键调到 -16 LUFS 另存。"
        }
    }

    // MARK: pickers

    private func chooseFiles() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.movie, .video, .audio]
        p.allowsOtherFileTypes = true
        p.allowsMultipleSelection = true
        p.canChooseDirectories = false
        p.title = L("选择视频")
        p.prompt = L("添加")
        if p.runModal() == .OK, !p.urls.isEmpty {
            store.add(urls: p.urls)
        }
    }

    private func chooseFolder() {
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.allowsMultipleSelection = false
        p.title = L("选择素材文件夹")
        p.prompt = L("选择")
        if p.runModal() == .OK, let u = p.url {
            store.setMontageFolder(u)
        }
    }

    private func chooseSRT() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [UTType(filenameExtension: "srt") ?? .plainText, .plainText]
        p.allowsOtherFileTypes = true
        p.allowsMultipleSelection = false
        p.title = L("选择 SRT 字幕文件")
        p.prompt = L("导入")
        let resp = p.runModal()
        if resp == .OK, let u = p.url {
            if let text = try? String(contentsOf: u, encoding: .utf8) {
                store.subtitleSRT = text
            } else {
                store.errorMessage = LF("读取字幕文件失败：%@（请确认是 UTF-8 文本）", u.lastPathComponent)
            }
        }
    }

    private func chooseWatermarkImage() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.image]
        p.allowsOtherFileTypes = true
        p.allowsMultipleSelection = false
        p.title = L("选择水印图片")
        p.prompt = L("选择")
        if p.runModal() == .OK, let u = p.url {
            store.wmImage = u
        }
    }
}
