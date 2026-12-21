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
    private var audioEngine: AVAudioEngine?
    private var audioFile: AVAudioFile?
    private var recordTimer: Timer?
    private var recordingURL: URL?
    private var livePCM = Data()
    private var liveLevel: Double = 0
    private var liveChunks: [Data] = []
    private var liveBusy = false
    private var liveEnding = false
    private var liveJob: SpeechJob?
    static let liveChunkBytes = 16000 * 2 * 5

    // Whisper 环境
    @Published var isInstallingWhisper = false
    @Published var whisperInstallLog: [String] = []
    @Published var whisperInstallError: String?

    // 导出
    @Published var lastDocxURL: URL?
    @Published var lastDocxName: String = ""

    // 大模型接口（会议纪要独立设置；首次读取旧的视频快剪配置作为默认值）
    @Published var llmEnabled: Bool = MeetingStore.initialLLMEnabled() {
        didSet { UserDefaults.standard.set(llmEnabled, forKey: "shoubian.meeting.llm.enabled") }
    }
    @Published var llmBaseURL: String = MeetingStore.initialLLMString("shoubian.meeting.llm.baseURL", legacy: "shoubian.llm.baseURL", fallback: "http://127.0.0.1:18500/v1") {
        didSet { UserDefaults.standard.set(llmBaseURL, forKey: "shoubian.meeting.llm.baseURL") }
    }
    @Published var llmModel: String = MeetingStore.initialLLMString("shoubian.meeting.llm.model", legacy: "shoubian.llm.model", fallback: "") {
        didSet { UserDefaults.standard.set(llmModel, forKey: "shoubian.meeting.llm.model") }
    }
    @Published var llmAPIKey: String = MeetingStore.initialLLMString("shoubian.meeting.llm.apiKey", legacy: "shoubian.llm.apiKey", fallback: VideoCutStore.defaultLLMKey()) {
        didSet { UserDefaults.standard.set(llmAPIKey, forKey: "shoubian.meeting.llm.apiKey") }
    }
    @Published var llmTestMessage = ""
    @Published var isTestingLLM = false

    private var speechJob: SpeechJob?

    var language: MeetingLanguage { MeetingLanguage.all.first(where: { $0.id == languageID }) ?? .auto }
    var target: MeetingTarget { MeetingTarget.all.first(where: { $0.id == targetID }) ?? .none }
    var isBusy: Bool { isTranscribing || isTranslating }
    var hasWhisper: Bool { VideoCutEngine.whisperReady }
    var currentText: String { tab == .original ? transcript : translation }
    var currentCharCount: Int { currentText.filter { !$0.isWhitespace }.count }
    var hasTranslation: Bool { !translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var llmConfig: VideoCutEngine.CutLLMConfig {
        VideoCutEngine.CutLLMConfig(enabled: llmEnabled,
                                    baseURL: llmBaseURL.trimmingCharacters(in: .whitespacesAndNewlines),
                                    model: llmModel.trimmingCharacters(in: .whitespacesAndNewlines),
                                    apiKey: llmAPIKey)
    }

    nonisolated static func initialLLMEnabled() -> Bool {
        let d = UserDefaults.standard
        if let v = d.object(forKey: "shoubian.meeting.llm.enabled") as? Bool { return v }
        return (d.object(forKey: "shoubian.llm.enabled") as? Bool) ?? true
    }

    nonisolated static func initialLLMString(_ key: String, legacy: String, fallback: String) -> String {
        let d = UserDefaults.standard
        if let v = d.string(forKey: key), !v.isEmpty { return v }
        if let v = d.string(forKey: legacy), !v.isEmpty { return v }
        return fallback
    }

    func testLLM() {
        guard !isTestingLLM else { return }
        var cfg = llmConfig
        cfg.enabled = true
        isTestingLLM = true
        llmTestMessage = L("正在测试连接…")
        Task.detached(priority: .userInitiated) { [weak self] in
            let r = await VideoCutEngine.llmTest(config: cfg)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isTestingLLM = false
                switch r {
                case .success(let msg): self.llmTestMessage = "✓ " + msg
                case .failure(let err): self.llmTestMessage = "✗ " + err.message
                }
            }
        }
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
        liveJob?.cancel()
        if isRecording { stopRecording(transcribe: false) }
        if isTranscribing && !isRecording {
            isTranscribing = false
            statusText = L("已停止转写")
        }
        if isTranslating {
            isTranslating = false
            statusText = L("已停止翻译")
        }
    }

    // MARK: - 话筒录音（边说边转：AVAudioEngine → 16k PCM → 每 7 秒一段 Whisper）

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
        guard VideoCutEngine.whisperReady else {
            errorMessage = L("本机 Whisper 模型还没准备好。请在右侧点「一键安装 Whisper 环境」后再试。")
            return
        }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let hw = input.outputFormat(forBus: 0)
        guard hw.sampleRate > 0, hw.channelCount > 0 else {
            errorMessage = L("无法开始录音：没有可用的麦克风。")
            return
        }
        guard let targetFmt = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true),
              let converter = AVAudioConverter(from: hw, to: targetFmt) else {
            errorMessage = L("无法开始录音：音频格式不支持。")
            return
        }
        let dir = MeetingStore.outputDirectory()
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmmss"
        let base = isEnglishUI ? "Recording" : "录音"
        let url = dir.appendingPathComponent("\(base)-\(df.string(from: Date())).wav")
        let file: AVAudioFile
        do {
            file = try AVAudioFile(forWriting: url, settings: targetFmt.settings, commonFormat: .pcmFormatInt16, interleaved: true)
        } catch {
            errorMessage = LF("无法开始录音：%@", error.localizedDescription)
            return
        }
        audioFile = file
        recordingURL = url
        livePCM.removeAll()
        liveLevel = 0
        liveChunks.removeAll()
        liveBusy = false
        liveEnding = false
        recordSeconds = 0
        levels = []
        transcript = ""
        translation = ""
        tab = .original
        lastDocxURL = nil
        lastDocxName = ""
        errorMessage = nil
        sourceURL = nil
        sourceName = ""
        isRecording = true
        isTranscribing = true
        progress = 0
        statusText = LF("正在录音 %@ · 实时转写中…", MeetingStore.timeText(0))
        let job = SpeechJob()
        speechJob = job
        liveJob = job
        input.installTap(onBus: 0, bufferSize: 4096, format: hw) { [weak self] buffer, _ in
            guard let self else { return }
            let ratio = targetFmt.sampleRate / hw.sampleRate
            let cap = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
            guard cap > 0, let out = AVAudioPCMBuffer(pcmFormat: targetFmt, frameCapacity: cap) else { return }
            var fed = false
            var err: NSError?
            let status = converter.convert(to: out, error: &err) { _, outStatus in
                if fed { outStatus.pointee = .noDataNow; return nil }
                fed = true
                outStatus.pointee = .haveData
                return buffer
            }
            if status == .error || out.frameLength == 0 { return }
            try? file.write(from: out)
            if let ptr = out.int16ChannelData?[0] {
                let count = Int(out.frameLength)
                let data = Data(bytes: ptr, count: count * MemoryLayout<Int16>.size)
                DispatchQueue.main.async { [weak self] in self?.appendLivePCM(data) }
            }
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            audioFile = nil
            isRecording = false
            isTranscribing = false
            errorMessage = LF("无法开始录音：%@", error.localizedDescription)
            return
        }
        audioEngine = engine
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.tickRecording() }
        }
        RunLoop.main.add(timer, forMode: .common)
        recordTimer = timer
    }

    private func appendLivePCM(_ data: Data) {
        livePCM.append(data)
        let count = data.count / 2
        if count > 0 {
            data.withUnsafeBytes { raw in
                let p = raw.bindMemory(to: Int16.self)
                var sum = 0.0
                let n = min(count, 512)
                for i in 0..<n {
                    let v = Double(p[i]) / 32768.0
                    sum += v * v
                }
                let rms = sqrt(sum / Double(n))
                liveLevel = max(0, min(1, rms * 6))
            }
        }
        let chunkBytes = MeetingStore.liveChunkBytes
        while livePCM.count >= chunkBytes {
            let chunk = Data(livePCM.prefix(chunkBytes))
            livePCM.removeFirst(chunkBytes)
            liveChunks.append(chunk)
        }
        if !liveChunks.isEmpty { drainLiveChunks() }
    }

    private func tickRecording() {
        guard isRecording else { return }
        recordSeconds += 0.1
        levels.append(liveLevel)
        if levels.count > 48 { levels.removeFirst(levels.count - 48) }
        statusText = LF("正在录音 %@ · 实时转写中…", MeetingStore.timeText(recordSeconds))
    }

    func stopRecording(transcribe: Bool = true) {
        guard isRecording else { return }
        recordTimer?.invalidate()
        recordTimer = nil
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
        audioFile = nil
        isRecording = false
        levels = []
        if let url = recordingURL {
            sourceURL = url
            sourceName = url.lastPathComponent
        }
        if !transcribe {
            liveChunks.removeAll()
            liveBusy = false
            liveEnding = false
            livePCM.removeAll()
            isTranscribing = false
            speechJob?.cancel()
            liveJob?.cancel()
            if let url = recordingURL { statusText = LF("录音已保存：%@", url.lastPathComponent) }
            return
        }
        if livePCM.count >= 16000 {
            liveChunks.append(livePCM)
        }
        livePCM.removeAll()
        liveEnding = true
        if let url = recordingURL {
            statusText = LF("正在完成最后一段…（%@）", url.lastPathComponent)
        }
        if liveChunks.isEmpty && !liveBusy {
            finishLiveSession()
        } else {
            drainLiveChunks()
        }
    }

    private func finishLiveSession() {
        liveEnding = false
        isTranscribing = false
        progress = 1
        let chars = transcript.filter { !$0.isWhitespace }.count
        if transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            statusText = L("没有识别到语音内容")
        } else {
            let paras = transcript.components(separatedBy: "\n\n").filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
            if hasTranslation {
                statusText = LF("实时转写完成 · %@ 段 · %@ 字 · 已翻译 → %@", String(paras), String(chars), target.displayName)
            } else {
                statusText = LF("实时转写完成 · %@ 段 · %@ 字", String(paras), String(chars))
            }
        }
    }

    private func drainLiveChunks() {
        guard !liveBusy else { return }
        guard !liveChunks.isEmpty else {
            if liveEnding && !isRecording { finishLiveSession() }
            return
        }
        liveBusy = true
        let pcm = liveChunks.removeFirst()
        let lang = language
        let target = self.target
        let llm = llmConfig
        let job = liveJob ?? SpeechJob()
        let wavURL = FileManager.default.temporaryDirectory.appendingPathComponent("shouban-live-\(UUID().uuidString).wav")
        do {
            try MeetingStore.wavData(pcm).write(to: wavURL, options: .atomic)
        } catch {
            liveBusy = false
            drainLiveChunks()
            return
        }
        Task.detached(priority: .userInitiated) { [weak self] in
            let r = await VideoCutEngine.transcribeWav(url: wavURL, languageCode: lang.code, job: job)
            var chunkText = ""
            var chunkTranslated = ""
            if case .success(let entries) = r {
                chunkText = MeetingEngine.plainText(from: entries).trimmingCharacters(in: .whitespacesAndNewlines)
                if !chunkText.isEmpty && !target.isNone && !job.cancelled {
                    if case .success(let t) = await MeetingEngine.translate(text: chunkText, target: target, llm: llm, job: nil) {
                        chunkTranslated = t.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
            }
            try? FileManager.default.removeItem(at: wavURL)
            await MainActor.run { [weak self] in
                guard let self else { return }
                if !job.cancelled {
                    if !chunkText.isEmpty {
                        if !self.transcript.isEmpty { self.transcript += "\n\n" }
                        self.transcript += chunkText
                        if !target.isNone {
                            if !self.translation.isEmpty { self.translation += "\n\n" }
                            self.translation += chunkTranslated.isEmpty ? chunkText : chunkTranslated
                        }
                    }
                }
                self.liveBusy = false
                if job.cancelled {
                    self.liveChunks.removeAll()
                    self.liveEnding = false
                    self.isTranscribing = false
                    return
                }
                self.drainLiveChunks()
            }
        }
    }

    static func wavData(_ pcm: Data, sampleRate: Int = 16000) -> Data {
        var d = Data()
        func le32(_ v: UInt32) {
            var x = v.littleEndian
            withUnsafeBytes(of: &x) { d.append(contentsOf: $0) }
        }
        func le16(_ v: UInt16) {
            var x = v.littleEndian
            withUnsafeBytes(of: &x) { d.append(contentsOf: $0) }
        }
        d.append(contentsOf: Array("RIFF".utf8))
        le32(UInt32(36 + pcm.count))
        d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8))
        le32(16)
        le16(1)
        le16(1)
        le32(UInt32(sampleRate))
        le32(UInt32(sampleRate * 2))
        le16(2)
        le16(16)
        d.append(contentsOf: Array("data".utf8))
        le32(UInt32(pcm.count))
        d.append(pcm)
        return d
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
