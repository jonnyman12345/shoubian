import Foundation
import SwiftUI
import AppKit
import AVFoundation
import UniformTypeIdentifiers

@MainActor
final class MeetingStore: ObservableObject {
    @Published var sourceURL: URL?
    @Published var sourceName: String = ""
    @Published var transcript: String = ""
    @Published var translation: String = ""
    @Published var tab: MeetingEngine.Mode = .original
    @Published var languageID: String = MeetingLanguage.auto.id
    @Published var targetID: String = MeetingTarget.none.id
    @Published var autoTranslate = false

    @Published var isTranscribing = false
    @Published var isTranslating = false
    @Published var progress: Double = 0
    @Published var statusText: String = ""
    @Published var errorMessage: String?

    // 录音
    @Published var isRecording = false
    @Published var recordSeconds: Double = 0
    @Published var levels: [Double] = []
    private var recorder: AVAudioRecorder?
    private var recordTimer: Timer?
    private var recordingURL: URL?

    // Whisper 环境
    @Published var isInstallingWhisper = false
    @Published var whisperInstallLog: [String] = []
    @Published var whisperInstallError: String?

    // 导出
    @Published var lastDocxURL: URL?
    @Published var lastDocxName: String = ""

    // 大模型开关（与视频快剪共享 shoubian.llm.* 配置）
    @Published var llmEnabled: Bool = (UserDefaults.standard.object(forKey: "shoubian.llm.enabled") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(llmEnabled, forKey: "shoubian.llm.enabled") }
    }

    private var speechJob: SpeechJob?

    var language: MeetingLanguage { MeetingLanguage.all.first(where: { $0.id == languageID }) ?? .auto }
    var target: MeetingTarget { MeetingTarget.all.first(where: { $0.id == targetID }) ?? .none }
    var isBusy: Bool { isTranscribing || isTranslating }
    var hasWhisper: Bool { VideoCutEngine.whisperReady }
    var currentText: String { tab == .original ? transcript : translation }
    var currentCharCount: Int { currentText.filter { !$0.isWhitespace }.count }
    var hasTranslation: Bool { !translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var llmConfig: VideoCutEngine.CutLLMConfig {
        let d = UserDefaults.standard
        let base = d.string(forKey: "shoubian.llm.baseURL") ?? "http://127.0.0.1:18500/v1"
        let model = d.string(forKey: "shoubian.llm.model") ?? ""
        let key = d.string(forKey: "shoubian.llm.apiKey") ?? VideoCutStore.defaultLLMKey()
        return VideoCutEngine.CutLLMConfig(enabled: llmEnabled,
                                            baseURL: base.trimmingCharacters(in: .whitespacesAndNewlines),
                                            model: model.trimmingCharacters(in: .whitespacesAndNewlines),
                                            apiKey: key)
    }

    static func outputDirectory() -> URL {
        let name = isEnglishUI ? "Shoubian Meeting Minutes" : "手边会议纪要"
        let base = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        let dir = base.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func timeText(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded()))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    // MARK: - 选择 / 载入录音文件

    func chooseAudio() {
        guard !isBusy, !isRecording else { return }
        let p = NSOpenPanel()
        p.allowedContentTypes = [.audio, .movie]
        p.allowsOtherFileTypes = true
        p.allowsMultipleSelection = false
        p.canChooseDirectories = false
        p.title = L("选择会议录音文件")
        p.prompt = L("选择")
        if p.runModal() == .OK, let u = p.url {
            load(url: u)
        }
    }

    func load(url: URL, autoTranscribe: Bool = true) {
        guard !isBusy, !isRecording else { return }
        guard let info = VideoCutEngine.probe(url) else {
            errorMessage = L("读不出这个文件：它可能不是音频/视频文件，或文件已损坏。")
            return
        }
        guard info.hasAudio else {
            errorMessage = L("这个文件里没有声音，换一个录音文件试试。")
            return
        }
        sourceURL = url
        sourceName = url.lastPathComponent
        transcript = ""
        translation = ""
        tab = .original
        lastDocxURL = nil
        lastDocxName = ""
        errorMessage = nil
        statusText = LF("已载入：%@", url.lastPathComponent)
        if autoTranscribe { startTranscribe() }
    }

    // MARK: - Whisper 转写

    func startTranscribe() {
        guard !isBusy, !isRecording, let url = sourceURL else { return }
        guard VideoCutEngine.whisperReady else {
            errorMessage = L("本机 Whisper 模型还没准备好。请在右侧点「一键安装 Whisper 环境」后再试。")
            return
        }
        guard let info = VideoCutEngine.probe(url) else {
            errorMessage = L("读不出音频文件信息。")
            return
        }
        guard info.hasAudio else {
            errorMessage = L("这个文件里没有声音，换一个录音文件试试。")
            return
        }
        let lang = language
        isTranscribing = true
        progress = 0
        translation = ""
        tab = .original
        errorMessage = nil
        statusText = LF("正在转写（%@）…", lang.displayName)
        let job = SpeechJob()
        speechJob = job
        Task.detached(priority: .userInitiated) { [weak self] in
            let result = await VideoCutEngine.transcribeAudio(url: url, languageCode: lang.code, job: job) { p in
                Task { @MainActor [weak self] in
                    self?.progress = p
                    self?.statusText = LF("正在转写（%@）… %@", lang.displayName, "\(Int(p * 100))%")
                }
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isTranscribing = false
                self.speechJob = nil
                self.progress = 1
                switch result {
                case .success(let entries):
                    let text = MeetingEngine.plainText(from: entries)
                    self.transcript = text
                    let count = text.filter { !$0.isWhitespace }.count
                    self.statusText = LF("转写完成 · %@ 段 · %@ 字", String(MeetingEngine.paragraphs(from: entries).count), String(count))
                    if self.autoTranslate && !self.target.isNone && !text.isEmpty {
                        self.startTranslate()
                    }
                case .failure(let err):
                    if err.message == "已停止" || job.cancelled {
                        self.statusText = L("已停止转写")
                    } else {
                        self.errorMessage = err.message
                        self.statusText = L("转写失败")
                    }
                }
            }
        }
    }

    // MARK: - 翻译

    func startTranslate() {
        guard !isBusy, !isRecording else { return }
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            errorMessage = L("还没有可翻译的文字。先导入录音文件或点击话筒录音，转写完成后再翻译。")
            return
        }
        let t = target
        guard !t.isNone else {
            errorMessage = L("请先在右侧「翻译为」里选择目标语言。")
            return
        }
        let llm = llmConfig
        isTranslating = true
        progress = 0
        errorMessage = nil
        statusText = LF("正在翻译 → %@…", t.displayName)
        let job = SpeechJob()
        speechJob = job
        Task.detached(priority: .userInitiated) { [weak self] in
            let result = await MeetingEngine.translate(text: text, target: t, llm: llm, job: job) { p in
                Task { @MainActor [weak self] in
                    self?.progress = p
                    self?.statusText = LF("正在翻译 → %@… %@", t.displayName, "\(Int(p * 100))%")
                }
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isTranslating = false
                self.speechJob = nil
                self.progress = 1
                switch result {
                case .success(let out):
                    self.translation = out
                    self.tab = .translation
                    self.statusText = LF("翻译完成 → %@", t.displayName)
                case .failure(let err):
                    if err.message == "已停止" || job.cancelled {
                        self.statusText = L("已停止翻译")
                    } else {
                        self.errorMessage = err.message
                        self.statusText = L("翻译失败")
                    }
                }
            }
        }
    }

    func cancelWork() {
        speechJob?.cancel()
        if isRecording { stopRecording(transcribe: false) }
    }

    // MARK: - 话筒录音

    func startRecording() {
        guard !isRecording, !isBusy else { return }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            beginRecording()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if granted { self.beginRecording() }
                    else { self.errorMessage = L("没有麦克风权限。请在「系统设置 → 隐私与安全性 → 麦克风」里勾选「手边」后重试。") }
                }
            }
        default:
            errorMessage = L("麦克风权限被关闭。请在「系统设置 → 隐私与安全性 → 麦克风」里勾选「手边」后重试。")
        }
    }

    private func beginRecording() {
        let dir = MeetingStore.outputDirectory()
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmmss"
        let base = isEnglishUI ? "Recording" : "录音"
        let url = dir.appendingPathComponent("\(base)-\(df.string(from: Date())).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        do {
            let r = try AVAudioRecorder(url: url, settings: settings)
            r.isMeteringEnabled = true
            r.prepareToRecord()
            guard r.record() else {
                errorMessage = L("无法开始录音：没有可用的麦克风。")
                return
            }
            recorder = r
            recordingURL = url
            recordSeconds = 0
            levels = []
            isRecording = true
            errorMessage = nil
            statusText = LF("正在录音 %@", MeetingStore.timeText(0))
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in self?.tickRecording() }
            }
            RunLoop.main.add(timer, forMode: .common)
            recordTimer = timer
        } catch {
            errorMessage = LF("无法开始录音：%@", error.localizedDescription)
        }
    }

    private func tickRecording() {
        guard isRecording else { return }
        recordSeconds += 0.1
        recorder?.updateMeters()
        let db = Double(recorder?.averagePower(forChannel: 0) ?? -160)
        let norm = max(0.0, min(1.0, (db + 55) / 55))
        levels.append(norm)
        if levels.count > 48 { levels.removeFirst(levels.count - 48) }
        statusText = LF("正在录音 %@", MeetingStore.timeText(recordSeconds))
    }

    func stopRecording(transcribe: Bool = true) {
        guard isRecording else { return }
        recordTimer?.invalidate()
        recordTimer = nil
        recorder?.stop()
        recorder = nil
        isRecording = false
        levels = []
        guard let url = recordingURL else { return }
        recordingURL = nil
        sourceURL = url
        sourceName = url.lastPathComponent
        transcript = ""
        translation = ""
        tab = .original
        lastDocxURL = nil
        lastDocxName = ""
        errorMessage = nil
        statusText = LF("录音已保存：%@", url.lastPathComponent)
        if transcribe { startTranscribe() }
    }

    // MARK: - Whisper 一键安装

    func installWhisper() {
        guard !isInstallingWhisper, !isBusy else { return }
        isInstallingWhisper = true
        whisperInstallError = nil
        whisperInstallLog = [L("准备安装 Whisper 环境…")]
        let job = SpeechJob()
        speechJob = job
        Task.detached(priority: .userInitiated) { [weak self] in
            let r = await VideoCutEngine.installWhisper(job: job) { line in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.whisperInstallLog.append(line)
                    if self.whisperInstallLog.count > 150 {
                        self.whisperInstallLog.removeFirst(self.whisperInstallLog.count - 150)
                    }
                }
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isInstallingWhisper = false
                self.speechJob = nil
                switch r {
                case .success:
                    self.whisperInstallLog.append(L("✓ 完成：Whisper 模型已就绪"))
                case .failure(let err):
                    self.whisperInstallError = err.message
                    self.whisperInstallLog.append("✗ " + err.message)
                }
            }
        }
    }

    func cancelWhisperInstall() {
        speechJob?.cancel()
    }

    // MARK: - 导出 Word

    func exportWord() {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            errorMessage = L("还没有可导出的文字。先转写录音，再导出 Word 文档。")
            return
        }
        let trans = translation.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let data = try MeetingEngine.docxData(sourceName: sourceName,
                                                   languageName: language.displayName,
                                                   transcript: text,
                                                   translation: trans,
                                                   targetName: target.displayName)
            let df = DateFormatter()
            df.dateFormat = "yyyyMMdd-HHmm"
            let base = isEnglishUI ? "Meeting-Minutes" : "会议纪要"
            let panel = NSSavePanel()
            panel.allowedContentTypes = [UTType(filenameExtension: "docx") ?? .data]
            panel.nameFieldStringValue = "\(base)-\(df.string(from: Date())).docx"
            panel.directoryURL = MeetingStore.outputDirectory()
            panel.title = L("导出 Word 文档")
            if panel.runModal() == .OK, let url = panel.url {
                try data.write(to: url, options: .atomic)
                lastDocxURL = url
                lastDocxName = url.lastPathComponent
                statusText = LF("已导出 Word 文档：%@", url.lastPathComponent)
            }
        } catch {
            errorMessage = LF("导出 Word 失败：%@", error.localizedDescription)
        }
    }

    // MARK: - Demo / CLI

    func loadDemo() {
        let zhText = """
        好的，我们开始本周的项目周会。首先请产品同学同步一下进度：新的会议纪要功能已经完成开发，支持录音转写、多语言翻译和 Word 导出，计划周五发布。

        接下来是技术这边，Whisper 模型已经在本地跑通，长录音会按五分钟分段处理，转写完成后可以直接复制或者导出。翻译优先走大模型，如果接口不通会自动回退到免费翻译。

        最后确认一下时间节点：周三完成测试，周四内部验收，周五上午发布。大家还有问题吗？没有的话今天就到这里，谢谢大家。
        """
        let enText = """
        Okay, let's start this week's project meeting. First, let's have product share the progress: the new meeting minutes feature has finished development and supports audio transcription, multilingual translation, and Word export. It's planned for release on Friday.

        Next, on the technical side, the Whisper model is already running locally. Long recordings are processed in five-minute chunks, and once transcription is done you can copy or export it directly. Translation uses the LLM first and automatically falls back to free translation if the API is unavailable.

        Finally, let's confirm the timeline: testing finishes Wednesday, internal acceptance on Thursday, and release Friday morning. Any questions? If not, that's all for today. Thank you everyone.
        """
        if isEnglishUI {
            sourceName = "Weekly Meeting.m4a"
            transcript = enText
            translation = zhText
            languageID = "en"
            targetID = MeetingTarget.all.first(where: { $0.code == "zh-CN" })?.id ?? "zh-CN"
        } else {
            sourceName = "周会录音.m4a"
            transcript = zhText
            translation = enText
            languageID = MeetingLanguage.auto.id
            targetID = "en"
        }
        tab = .original
        sourceURL = nil
        lastDocxURL = nil
        lastDocxName = ""
        errorMessage = nil
        statusText = LF("转写完成 · 3 段 · %@ 字", String(transcript.filter { !$0.isWhitespace }.count))
    }

    func loadRecordingDemo() {
        isRecording = true
        recordSeconds = 23.4
        var demoLevels: [Double] = []
        for i in 0..<34 {
            let a = abs(sin(Double(i) * 0.55))
            let b = 0.5 + 0.5 * abs(cos(Double(i) * 0.23))
            demoLevels.append(0.15 + 0.85 * a * b)
        }
        levels = demoLevels
        statusText = LF("正在录音 %@", MeetingStore.timeText(recordSeconds))
    }
}
