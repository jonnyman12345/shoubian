import Foundation
import SwiftUI
import AppKit

enum CutModule: String, CaseIterable, Identifiable {
    case filter = "去停顿"
    case split = "分割"
    case montage = "混剪"
    case subtitle = "字幕"
    case watermark = "水印"
    case convert = "转换"
    case review = "审片"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .filter: return "speaker.slash"
        case .split: return "square.split.2x1"
        case .montage: return "square.stack.3d.up"
        case .subtitle: return "captions.bubble"
        case .watermark: return "seal"
        case .convert: return "arrow.left.arrow.right"
        case .review: return "checkmark.shield"
        }
    }

    var tagline: String {
        switch self {
        case .filter: return "剪掉口播里的停顿，三档可选"
        case .split: return "按镜头或时长切成一段段"
        case .montage: return "素材文件夹拼成指定时长成片"
        case .subtitle: return "语音识别生成字幕，或导入 SRT 烧进画面"
        case .watermark: return "给视频加文字或图片水印"
        case .convert: return "转成 MP4，或提取音频"
        case .review: return "发之前查声音、黑屏、画质和拍摄地点"
        }
    }

    var actionTitle: String {
        switch self {
        case .filter: return "开始去停顿"
        case .split: return "开始分割"
        case .montage: return "开始混剪"
        case .subtitle: return "烧录字幕"
        case .watermark: return "添加水印"
        case .convert: return "开始转换"
        case .review: return "开始检查"
        }
    }
}

struct CutItem: Identifiable {
    let id = UUID()
    var url: URL
    var info: CutMediaInfo?
    let name: String

    init(url: URL) {
        self.url = url
        self.name = url.lastPathComponent
    }
}

@MainActor
final class VideoCutStore: ObservableObject {
    @Published var module: CutModule = .filter
    @Published var items: [CutItem] = []
    @Published var filterMode: CutFilterMode = .refined
    @Published var filterAnalyses: [String: [CutFilterMode: PauseAnalysis]] = [:]
    @Published var analyzing = false

    @Published var splitMode: CutSplitMode = .byDuration
    @Published var splitSeconds: String = "30"

    @Published var montageFolder: URL?
    @Published var montageSeconds: String = "15"
    @Published var montageRandom = true
    @Published var montageMute = false

    @Published var convertTarget: CutConvertTarget = .mp4

    // 字幕
    @Published var subtitleSRT = ""
    @Published var subtitleSize: CutSubtitleSize = .medium
    @Published var speechLanguage: CutSpeechLanguage = .chinese
    @Published var translateTarget: CutTranslateTarget = .none
    @Published var isTranscribing = false
    @Published var isTranslating = false
    @Published var transcribeProgress: Double = 0

    // 大模型翻译（OpenAI 兼容接口，默认指向本机 Strata）
    @Published var llmEnabled: Bool = (UserDefaults.standard.object(forKey: "shoubian.llm.enabled") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(llmEnabled, forKey: "shoubian.llm.enabled") }
    }
    @Published var llmBaseURL: String = (UserDefaults.standard.string(forKey: "shoubian.llm.baseURL") ?? "http://127.0.0.1:18500/v1") {
        didSet { UserDefaults.standard.set(llmBaseURL, forKey: "shoubian.llm.baseURL") }
    }
    @Published var llmModel: String = (UserDefaults.standard.string(forKey: "shoubian.llm.model") ?? "") {
        didSet { UserDefaults.standard.set(llmModel, forKey: "shoubian.llm.model") }
    }
    @Published var llmAPIKey: String = (UserDefaults.standard.string(forKey: "shoubian.llm.apiKey") ?? VideoCutStore.defaultLLMKey()) {
        didSet { UserDefaults.standard.set(llmAPIKey, forKey: "shoubian.llm.apiKey") }
    }
    @Published var llmTestMessage = ""
    @Published var isTestingLLM = false

    // Whisper 环境一键安装
    @Published var isInstallingWhisper = false
    @Published var whisperInstallLog: [String] = []
    @Published var whisperInstallError: String?

    var llmConfig: VideoCutEngine.CutLLMConfig {
        VideoCutEngine.CutLLMConfig(enabled: llmEnabled,
                                    baseURL: llmBaseURL.trimmingCharacters(in: .whitespacesAndNewlines),
                                    model: llmModel.trimmingCharacters(in: .whitespacesAndNewlines),
                                    apiKey: llmAPIKey.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// 本机 Strata 的 api_key（环境变量或 ~/.strata/data/native-instances/*.json），找不到就留空。
    nonisolated static func defaultLLMKey() -> String {
        let env = ProcessInfo.processInfo.environment["STRATA_API_KEY"] ?? ""
        if !env.isEmpty { return env }
        let dir = NSHomeDirectory() + "/.strata/data/native-instances"
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return "" }
        for f in files where f.hasSuffix(".json") {
            if let data = FileManager.default.contents(atPath: dir + "/" + f),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let key = obj["api_key"] as? String, !key.isEmpty {
                return key
            }
        }
        return ""
    }

    func installWhisper() {
        guard !isInstallingWhisper, !isWorking else { return }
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

    func testLLM() {
        guard !isTestingLLM else { return }
        var cfg = llmConfig
        cfg.enabled = true
        isTestingLLM = true
        llmTestMessage = L("正在测试连接…")
        Task.detached(priority: .userInitiated) { [weak self] in
            let r = await VideoCutEngine.llmTest(config: cfg)
            await MainActor.run {
                guard let self else { return }
                self.isTestingLLM = false
                switch r {
                case .success(let msg): self.llmTestMessage = "✓ " + msg
                case .failure(let err): self.llmTestMessage = "✗ " + err.message
                }
            }
        }
    }

    // 水印
    @Published var wmKind: CutWatermarkKind = .text
    @Published var wmText = "@手边"
    @Published var wmSize: CutWatermarkSize = .medium
    @Published var wmOpacity: Double = 0.6
    @Published var wmLightText = true
    @Published var wmPosition: CutWatermarkPosition = .bottomRight
    @Published var wmImage: URL?
    @Published var wmImageScale: Double = 0.22

    @Published var reviewResults: [CutReviewResult] = []

    @Published var isWorking = false
    @Published var progress: Double = 0
    @Published var statusText = ""
    @Published var errorMessage: String?
    @Published var results: [URL] = []
    @Published var lastOutputURL: URL?
    @Published var lastOutputDetail = ""

    let hasFFmpeg: Bool = VideoCutEngine.hasFFmpeg
    private var token: CutCancelToken?
    private var speechJob: SpeechJob?
    private var analyzedPaths: Set<String> = []

    var subtitleEntriesCount: Int {
        VideoCutEngine.parseSRT(subtitleSRT).count
    }

    // MARK: module / items

    func selectModule(_ m: CutModule) {
        module = m
        if m == .filter { analyzeFilter() }
    }

    func add(urls: [URL]) {
        var videos: [URL] = []
        for u in urls {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue {
                if module == .montage {
                    montageFolder = u
                } else {
                    videos.append(contentsOf: VideoCutEngine.collectVideos(in: u))
                }
            } else if VideoCutEngine.isVideoURL(u) || VideoCutEngine.isAudioURL(u) {
                videos.append(u)
            }
        }
        if module == .montage && montageFolder == nil, let first = videos.first {
            montageFolder = first.deletingLastPathComponent()
        }
        if module == .montage { return }
        var added = false
        for v in videos where !items.contains(where: { $0.url.path == v.path }) {
            items.append(CutItem(url: v))
            added = true
        }
        if added {
            results = []
            reviewResults = []
            probePending()
            if module == .filter { analyzeFilter() }
        }
    }

    func removeItem(_ id: UUID) {
        items.removeAll { $0.id == id }
    }

    func clearItems() {
        items = []
        results = []
        reviewResults = []
        filterAnalyses = [:]
        analyzedPaths = []
    }

    func setMontageFolder(_ url: URL) {
        montageFolder = url
        if module != .montage { module = .montage }
    }

    func clearMontageFolder() {
        montageFolder = nil
    }

    static func formatTime(_ s: Double) -> String {
        if isEnglishUI {
            if s < 60 { return String(format: "%.1fs", s) }
            let m = Int(s) / 60
            let sec = s - Double(m * 60)
            return String(format: "%dm %.0fs", m, sec)
        }
        if s < 60 { return String(format: "%.1f 秒", s) }
        let m = Int(s) / 60
        let sec = s - Double(m * 60)
        return String(format: "%d 分 %.0f 秒", m, sec)
    }

    static func formatDuration(_ s: Double) -> String {
        guard s > 0 else { return "—" }
        let total = Int(s.rounded())
        let m = total / 60
        let sec = total % 60
        if m >= 60 {
            return String(format: "%d:%02d:%02d", m / 60, m % 60, sec)
        }
        return String(format: "%d:%02d", m, sec)
    }

    private func probePending() {
        let pending = items.filter { $0.info == nil }
        guard !pending.isEmpty else { return }
        Task.detached(priority: .utility) { [weak self] in
            var map: [String: CutMediaInfo] = [:]
            for it in pending {
                if let info = VideoCutEngine.probe(it.url) { map[it.url.path] = info }
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                for i in self.items.indices {
                    if let info = map[self.items[i].url.path] { self.items[i].info = info }
                }
                if self.module == .filter { self.analyzeFilter() }
            }
        }
    }

    // MARK: pause analysis

    func analyzeFilter() {
        let pending = items.filter { !analyzedPaths.contains($0.url.path) }
        guard !pending.isEmpty, !analyzing else { return }
        for p in pending { analyzedPaths.insert(p.url.path) }
        analyzing = true
        let snapshot = pending
        Task.detached(priority: .utility) { [weak self] in
            var out: [String: [CutFilterMode: PauseAnalysis]] = [:]
            for it in snapshot {
                let dur = it.info?.duration ?? VideoCutEngine.probe(it.url)?.duration ?? 0
                if dur > 0 { out[it.url.path] = VideoCutEngine.analyzeAllModes(url: it.url, duration: dur) }
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.filterAnalyses.merge(out) { _, new in new }
                self.analyzing = false
                if self.module == .filter { self.analyzeFilter() }
            }
        }
    }

    func analysis(for item: CutItem, mode: CutFilterMode? = nil) -> PauseAnalysis? {
        filterAnalyses[item.url.path]?[mode ?? filterMode]
    }

    // MARK: start / cancel

    func start() {
        guard !isWorking else { return }
        guard hasFFmpeg else {
            errorMessage = L("未找到 ffmpeg。请先安装（终端执行 brew install ffmpeg），再重新打开手边。")
            return
        }
        switch module {
        case .filter: startFilter()
        case .split: startSplit()
        case .montage: startMontage()
        case .subtitle: startSubtitle()
        case .watermark: startWatermark()
        case .convert: startConvert()
        case .review: startReview()
        }
    }

    func cancel() {
        if isTranscribing || isTranslating {
            speechJob?.cancel()
            statusText = L("正在停止…")
            return
        }
        token?.cancel()
        statusText = L("正在停止…")
    }

    private func beginWork(_ text: String) -> CutCancelToken {
        isWorking = true
        progress = 0
        statusText = text
        errorMessage = nil
        results = []
        let tok = CutCancelToken()
        token = tok
        VideoCutEngine.ensureOutputDir()
        return tok
    }

    private func endWork() {
        isWorking = false
        token = nil
    }

    private func update(_ p: Double, _ text: String? = nil) {
        progress = max(0, min(1, p))
        if let text { statusText = text }
    }

    private func setProgress(_ p: Double) {
        progress = max(0, min(1, p))
    }

    private func fail(_ message: String) {
        isWorking = false
        token = nil
        statusText = ""
        errorMessage = message
    }

    // MARK: filter

    private func startFilter() {
        guard !items.isEmpty else {
            errorMessage = L("请先把视频拖进来")
            return
        }
        if analyzing {
            errorMessage = L("正在分析停顿，请稍等几秒再开始")
            return
        }
        let mode = filterMode
        let jobs: [(CutItem, PauseAnalysis)] = items.compactMap { item in
            guard let a = filterAnalyses[item.url.path]?[mode], a.canCut else { return nil }
            return (item, a)
        }
        guard !jobs.isEmpty else {
            errorMessage = L("选中的视频没有可剪的停顿（或还没分析完），换一档模式再试。")
            return
        }
        let tok = beginWork(L("准备去停顿…"))
        let total = jobs.reduce(0.0) { $0 + $1.1.keptDuration }
        let outDir = VideoCutEngine.outputBase
        Task.detached(priority: .userInitiated) { [weak self] in
            var done = 0.0
            var outs: [URL] = []
            var errs: [String] = []
            for (i, job) in jobs.enumerated() {
                if tok.isCancelled { break }
                let (item, analysis) = job
                let out = VideoCutEngine.uniqueURL(outDir, "\(VideoCutEngine.baseName(item.url))_\(mode.rawValue).mp4")
                let hasAudio = item.info?.hasAudio ?? true
                let base = done
                await MainActor.run { [weak self] in
                    self?.statusText = LF("正在去停顿 %@/%@：%@", String(i + 1), String(jobs.count), item.name)
                }
                let r = VideoCutEngine.runFilter(url: item.url, mode: mode, analysis: analysis, outURL: out,
                                                 hasAudio: hasAudio, token: tok) { p in
                    Task { @MainActor [weak self] in
                        self?.setProgress((base + p * analysis.keptDuration) / max(total, 0.1))
                    }
                }
                if r.ok {
                    outs.append(out)
                    done += analysis.keptDuration
                } else if !r.cancelled {
                    errs.append("\(item.name)：\(VideoCutEngine.shortError(r.log))")
                }
            }
            let cancelled = tok.isCancelled
            await MainActor.run { [weak self] in
                self?.finishFilter(outs: outs, errors: errs, cancelled: cancelled, mode: mode)
            }
        }
    }

    private func finishFilter(outs: [URL], errors: [String], cancelled: Bool, mode: CutFilterMode) {
        endWork()
        results = outs
        if cancelled {
            statusText = outs.isEmpty ? L("已停止，未生成文件") : LF("已停止 · 已生成 %@ 个", String(outs.count))
            if let u = outs.last { lastOutputURL = u; lastOutputDetail = LF("已停止 · 已生成 %@ 个", String(outs.count)) }
            return
        }
        if !errors.isEmpty {
            statusText = LF("完成，%@ 个失败", String(errors.count))
            errorMessage = errors.joined(separator: "\n")
        } else {
            statusText = LF("完成 · 生成 %@ 个文件", String(outs.count))
        }
        if let u = outs.first {
            progress = 1
            lastOutputURL = u
            lastOutputDetail = LF("去停顿 · %@ · %@ 个", L(mode.rawValue), String(outs.count))
            NSWorkspace.shared.activateFileViewerSelecting([u])
        }
    }

    // MARK: split

    private func startSplit() {
        guard !items.isEmpty else {
            errorMessage = L("请先把视频拖进来")
            return
        }
        let mode = splitMode
        let seconds = Double(splitSeconds.trimmingCharacters(in: .whitespaces)) ?? 0
        if mode == .byDuration && seconds < 1 {
            errorMessage = L("每段时长至少 1 秒")
            return
        }
        let tok = beginWork(L("准备分割…"))
        let snapshot = items
        Task.detached(priority: .userInitiated) { [weak self] in
            var outs: [URL] = []
            var errs: [String] = []
            let count = max(1, snapshot.count)
            var cancelled = false
            for (idx, item) in snapshot.enumerated() {
                if tok.isCancelled { cancelled = true; break }
                let info = item.info ?? VideoCutEngine.probe(item.url)
                guard let info, info.duration > 0 else {
                    errs.append(LF("%@：读不出文件信息", item.name))
                    continue
                }
                var shots: [Double] = []
                if mode == .byShot {
                    await MainActor.run { [weak self] in
                        self?.statusText = LF("正在检测镜头 %@/%@：%@", String(idx + 1), String(count), item.name)
                    }
                    shots = VideoCutEngine.detectShotTimes(url: item.url)
                    if shots.isEmpty {
                        errs.append(LF("%@：没有检测到明显的镜头切换，可改用「按时长」", item.name))
                        continue
                    }
                }
                let segs = VideoCutEngine.splitSegments(duration: info.duration, mode: mode, seconds: seconds, shots: shots)
                guard segs.count >= 1 else {
                    errs.append(LF("%@：切不出片段", item.name))
                    continue
                }
                let folder = VideoCutEngine.uniqueURL(VideoCutEngine.outputBase, "\(VideoCutEngine.baseName(item.url))_分割")
                await MainActor.run { [weak self] in
                    self?.statusText = LF("正在分割 %@/%@：%@（%@ 段）", String(idx + 1), String(count), item.name, String(segs.count))
                }
                let baseProgress = Double(idx) / Double(count)
                let r = VideoCutEngine.runSplit(url: item.url, segments: segs, outDir: folder,
                                                prefix: VideoCutEngine.baseName(item.url),
                                                hasAudio: info.hasAudio, token: tok,
                                                overall: { p in
                                                    Task { @MainActor [weak self] in
                                                        self?.setProgress(baseProgress + p / Double(count))
                                                    }
                                                })
                if let err = r.error { errs.append("\(item.name)：\(err)") }
                outs.append(contentsOf: r.urls)
                if r.cancelled { cancelled = true; break }
            }
            await MainActor.run { [weak self] in
                self?.finishSplit(outs: outs, errors: errs, cancelled: cancelled)
            }
        }
    }

    private func finishSplit(outs: [URL], errors: [String], cancelled: Bool) {
        endWork()
        results = outs
        if cancelled {
            statusText = outs.isEmpty ? L("已停止，未生成文件") : LF("已停止 · 已生成 %@ 段", String(outs.count))
            return
        }
        if !errors.isEmpty {
            statusText = LF("完成，%@ 个失败", String(errors.count))
            errorMessage = errors.joined(separator: "\n")
        } else {
            statusText = LF("完成 · 生成 %@ 个片段", String(outs.count))
        }
        if let first = outs.first {
            progress = 1
            lastOutputURL = first
            lastOutputDetail = LF("分割 · %@ 段", String(outs.count))
            let folder = first.deletingLastPathComponent()
            NSWorkspace.shared.activateFileViewerSelecting([first])
            _ = folder
        }
    }

    // MARK: montage

    private func startMontage() {
        guard let folder = montageFolder else {
            errorMessage = L("请先选择或拖入素材文件夹")
            return
        }
        guard let target = Double(montageSeconds.trimmingCharacters(in: .whitespaces)), target >= 1 else {
            errorMessage = L("目标时长至少 1 秒")
            return
        }
        let random = montageRandom
        let mute = montageMute
        let tok = beginWork(L("正在读取素材…"))
        Task.detached(priority: .userInitiated) { [weak self] in
            let r = VideoCutEngine.runMontage(folder: folder, target: target, random: random, mute: mute,
                                              token: tok) { p in
                Task { @MainActor [weak self] in
                    self?.setProgress(p)
                    self?.statusText = L("正在生成混剪…")
                }
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.endWork()
                if let url = r.url {
                    self.results = [url]
                    self.progress = 1
                    self.statusText = L("完成 · 混剪已生成")
                    self.lastOutputURL = url
                    self.lastOutputDetail = L("混剪") + " · " + LF("%@ 秒", String(Int(target))) + (mute ? " · " + L("静音") : "")
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                } else if r.cancelled {
                    self.statusText = L("已停止，未生成文件")
                } else {
                    self.fail(r.error ?? L("混剪失败"))
                }
            }
        }
    }

    // MARK: convert

    private func startConvert() {
        guard !items.isEmpty else {
            errorMessage = L("请先把视频拖进来")
            return
        }
        let target = convertTarget
        let tok = beginWork(L("准备转换…"))
        let snapshot = items
        let outDir = VideoCutEngine.outputBase
        Task.detached(priority: .userInitiated) { [weak self] in
            var outs: [URL] = []
            var errs: [String] = []
            let total = snapshot.reduce(0.0) { $0 + max(1.0, $1.info?.duration ?? 1) }
            var done = 0.0
            for (i, item) in snapshot.enumerated() {
                if tok.isCancelled { break }
                let info = item.info ?? VideoCutEngine.probe(item.url)
                let dur = info?.duration ?? 0
                if target == .mp4 && !(info?.hasVideo ?? true) {
                    errs.append(LF("%@：不是视频，无法转成 MP4", item.name))
                    continue
                }
                if (target == .m4a || target == .mp3) && !(info?.hasAudio ?? false) {
                    errs.append(LF("%@：没有声音，无法提取音频", item.name))
                    continue
                }
                let name: String = {
                    switch target {
                    case .mp4: return "\(VideoCutEngine.baseName(item.url)).mp4"
                    case .m4a: return "\(VideoCutEngine.baseName(item.url))_音频.m4a"
                    case .mp3: return "\(VideoCutEngine.baseName(item.url))_音频.mp3"
                    }
                }()
                let out = VideoCutEngine.uniqueURL(outDir, name)
                await MainActor.run { [weak self] in
                    self?.statusText = LF("正在转换 %@/%@：%@", String(i + 1), String(snapshot.count), item.name)
                }
                let base = done
                let r = VideoCutEngine.runConvert(url: item.url, target: target, outURL: out, duration: dur,
                                                  hasAudio: info?.hasAudio ?? true, token: tok) { p in
                    Task { @MainActor [weak self] in
                        self?.setProgress((base + p * max(1, dur)) / max(total, 0.1))
                    }
                }
                if r.ok {
                    outs.append(out)
                    done += max(1, dur)
                } else if !r.cancelled {
                    errs.append("\(item.name)：\(VideoCutEngine.shortError(r.log))")
                }
            }
            let cancelled = tok.isCancelled
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.endWork()
                self.results = outs
                if cancelled {
                    self.statusText = outs.isEmpty ? L("已停止，未生成文件") : LF("已停止 · 已生成 %@ 个", String(outs.count))
                } else if !errs.isEmpty {
                    self.statusText = LF("完成，%@ 个失败", String(errs.count))
                    self.errorMessage = errs.joined(separator: "\n")
                } else {
                    self.statusText = LF("完成 · 生成 %@ 个文件", String(outs.count))
                }
                if let u = outs.first {
                    if !cancelled { self.progress = 1 }
                    self.lastOutputURL = u
                    self.lastOutputDetail = LF("%@ · %@ 个", L(target.rawValue), String(outs.count))
                    NSWorkspace.shared.activateFileViewerSelecting([u])
                }
            }
        }
    }

    // MARK: subtitle

    private func startSubtitle() {
        guard !items.isEmpty else {
            errorMessage = L("请先把视频拖进来")
            return
        }
        let entries = VideoCutEngine.parseSRT(subtitleSRT)
        guard !entries.isEmpty else {
            errorMessage = L("字幕内容为空，或 SRT 格式无法解析（需要「序号 / 时间 --> 时间 / 文字」的 SRT 格式）")
            return
        }
        let size = subtitleSize
        let tok = beginWork(L("准备烧录字幕…"))
        let snapshot = items
        let outDir = VideoCutEngine.outputBase
        Task.detached(priority: .userInitiated) { [weak self] in
            var outs: [URL] = []
            var errs: [String] = []
            let total = snapshot.reduce(0.0) { $0 + max(1.0, $1.info?.duration ?? 1) }
            var done = 0.0
            for (i, item) in snapshot.enumerated() {
                if tok.isCancelled { break }
                let info = item.info ?? VideoCutEngine.probe(item.url)
                guard let info else { errs.append(LF("%@：读不出文件信息", item.name)); continue }
                guard info.hasVideo else { errs.append(LF("%@：不是视频，无法烧录字幕", item.name)); continue }
                let out = VideoCutEngine.uniqueURL(outDir, "\(VideoCutEngine.baseName(item.url))_字幕.mp4")
                await MainActor.run { [weak self] in
                    self?.statusText = LF("正在烧录字幕 %@/%@：%@", String(i + 1), String(snapshot.count), item.name)
                }
                let base = done
                let r = VideoCutEngine.runBurnSubtitle(url: item.url, outURL: out, entries: entries, size: size,
                                                       info: info, token: tok) { p in
                    Task { @MainActor [weak self] in
                        self?.setProgress((base + p * max(1, info.duration)) / max(total, 0.1))
                    }
                }
                if r.ok {
                    outs.append(out)
                    done += max(1, info.duration)
                } else if !r.cancelled {
                    errs.append("\(item.name)：\(VideoCutEngine.shortError(r.log))")
                }
            }
            let cancelled = tok.isCancelled
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.endWork()
                self.results = outs
                if cancelled {
                    self.statusText = outs.isEmpty ? L("已停止，未生成文件") : LF("已停止 · 已生成 %@ 个", String(outs.count))
                } else if !errs.isEmpty {
                    self.statusText = LF("完成，%@ 个失败", String(errs.count))
                    self.errorMessage = errs.joined(separator: "\n")
                } else {
                    self.statusText = LF("完成 · 烧录 %@ 个字幕视频", String(outs.count))
                }
                if let u = outs.first {
                    if !cancelled { self.progress = 1 }
                    self.lastOutputURL = u
                    self.lastOutputDetail = LF("字幕 · %@ 条 · %@", String(entries.count), L(size.rawValue))
                    NSWorkspace.shared.activateFileViewerSelecting([u])
                }
            }
        }
    }

    /// 读取当前已加载的视频（不是麦克风），本地语音识别生成字幕；选择「翻译为」时会接着翻译。
    func startTranscribe() {
        guard !isWorking else { return }
        guard let item = items.first else {
            errorMessage = L("请先把要转字幕的视频拖进来")
            return
        }
        let language = speechLanguage
        if !VideoCutEngine.whisperReady {
            let avail = VideoCutEngine.speechAvailable(locale: language.locale)
            guard avail.ok else {
                errorMessage = avail.message
                return
            }
        }
        let target = translateTarget
        isWorking = true
        isTranscribing = true
        transcribeProgress = 0
        progress = 0
        statusText = VideoCutEngine.whisperReady ? L("正在用本机 Whisper 模型识别加载的视频…") : L("正在准备识别加载的视频…")
        errorMessage = nil
        let job = SpeechJob()
        speechJob = job
        let duration = item.info?.duration ?? VideoCutEngine.probe(item.url)?.duration ?? 0
        let transcribeShare = target == .none ? 1.0 : 0.65
        let llm = llmConfig
        Task.detached(priority: .userInitiated) { [weak self] in
            let result = await VideoCutEngine.transcribe(url: item.url, duration: duration, locale: language.locale, job: job) { p in
                Task { @MainActor [weak self] in
                    self?.transcribeProgress = p
                    self?.progress = p * transcribeShare
                    self?.statusText = LF("正在识别视频声音（%@）… %@", L(language.rawValue), "\(Int(p * 100))%")
                }
            }
            switch result {
            case .failure(let err):
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.isWorking = false
                    self.isTranscribing = false
                    self.speechJob = nil
                    self.progress = 0
                    if err.message == L("已停止") || err.message == "已停止" {
                        self.statusText = L("已停止")
                    } else {
                        self.statusText = ""
                        self.errorMessage = err.message
                    }
                }
            case .success(let entries):
                if target == .none {
                    await MainActor.run { [weak self] in
                        guard let self else { return }
                        self.isWorking = false
                        self.isTranscribing = false
                        self.speechJob = nil
                        self.subtitleSRT = VideoCutEngine.buildSRT(entries)
                        self.progress = 1
                        self.transcribeProgress = 1
                        self.statusText = LF("视频转字幕完成 · %@ 条（%@）", String(entries.count), L(language.rawValue))
                    }
                    return
                }
                await MainActor.run { [weak self] in
                    self?.statusText = LF("识别完成 %@ 条，正在翻译为 %@…", String(entries.count), L(target.rawValue))
                }
                let translated = await VideoCutEngine.translate(entries: entries, to: target, job: job, llm: llm) { p in
                    Task { @MainActor [weak self] in
                        self?.progress = transcribeShare + p * (1 - transcribeShare)
                        self?.statusText = LF("正在翻译为 %@… %@", L(target.rawValue), "\(Int(p * 100))%")
                    }
                }
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.isWorking = false
                    self.isTranscribing = false
                    self.isTranslating = false
                    self.speechJob = nil
                    switch translated {
                    case .success(let out):
                        self.subtitleSRT = VideoCutEngine.buildSRT(out)
                        self.progress = 1
                        self.transcribeProgress = 1
                        self.statusText = LF("视频转字幕并翻译完成 · %@ 条 → %@", String(out.count), L(target.rawValue))
                    case .failure(let err):
                        self.subtitleSRT = VideoCutEngine.buildSRT(entries)
                        self.progress = 1
                        self.transcribeProgress = 1
                        if err.message == L("已停止") || err.message == "已停止" {
                            self.statusText = L("已停止翻译，保留识别出的原字幕")
                        } else {
                            self.statusText = L("视频转字幕完成 · 翻译失败（保留原语言字幕）")
                            self.errorMessage = err.message
                        }
                    }
                }
            }
        }
    }

    /// Translate the SRT currently in the editor into the chosen target language.
    func startTranslate() {
        guard !isWorking else { return }
        guard translateTarget.code != nil else {
            errorMessage = L("请先在「翻译为」里选择目标语言（中文 / English / 日本語 / 한국어）")
            return
        }
        let target = translateTarget
        let entries = VideoCutEngine.parseSRT(subtitleSRT)
        guard !entries.isEmpty else {
            errorMessage = L("字幕内容为空或 SRT 无法解析，先「视频转字幕」、导入或粘贴 SRT 后再翻译")
            return
        }
        isWorking = true
        isTranslating = true
        progress = 0
        statusText = LF("正在翻译字幕 → %@…", L(target.rawValue))
        errorMessage = nil
        let job = SpeechJob()
        speechJob = job
        let llm = llmConfig
        Task.detached(priority: .userInitiated) { [weak self] in
            let result = await VideoCutEngine.translate(entries: entries, to: target, job: job, llm: llm) { p in
                Task { @MainActor [weak self] in
                    self?.progress = p
                    self?.statusText = LF("正在翻译字幕 → %@… %@", L(target.rawValue), "\(Int(p * 100))%")
                }
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isWorking = false
                self.isTranslating = false
                self.speechJob = nil
                switch result {
                case .success(let out):
                    self.subtitleSRT = VideoCutEngine.buildSRT(out)
                    self.progress = 1
                    self.statusText = LF("翻译完成 · %@ 条 → %@", String(out.count), L(target.rawValue))
                case .failure(let err):
                    self.progress = 0
                    if err.message == L("已停止") || err.message == "已停止" {
                        self.statusText = L("已停止，原字幕保留")
                    } else {
                        self.statusText = ""
                        self.errorMessage = err.message
                    }
                }
            }
        }
    }

    // MARK: watermark

    private func startWatermark() {
        guard !items.isEmpty else {
            errorMessage = L("请先把视频拖进来")
            return
        }
        var config = CutWatermarkConfig()
        config.kind = wmKind
        config.text = wmText
        config.size = wmSize
        config.opacity = wmOpacity
        config.lightText = wmLightText
        config.position = wmPosition
        config.imageURL = wmImage
        config.imageScale = wmImageScale
        switch wmKind {
        case .text:
            guard !wmText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                errorMessage = L("请填写水印文字")
                return
            }
        case .image:
            guard wmImage != nil else {
                errorMessage = L("请先选择水印图片（PNG 透明底效果最好）")
                return
            }
        }
        let tok = beginWork(L("准备添加水印…"))
        let snapshot = items
        let outDir = VideoCutEngine.outputBase
        Task.detached(priority: .userInitiated) { [weak self] in
            var outs: [URL] = []
            var errs: [String] = []
            let total = snapshot.reduce(0.0) { $0 + max(1.0, $1.info?.duration ?? 1) }
            var done = 0.0
            for (i, item) in snapshot.enumerated() {
                if tok.isCancelled { break }
                let info = item.info ?? VideoCutEngine.probe(item.url)
                guard let info else { errs.append(LF("%@：读不出文件信息", item.name)); continue }
                guard info.hasVideo else { errs.append(LF("%@：不是视频，无法加水印", item.name)); continue }
                let out = VideoCutEngine.uniqueURL(outDir, "\(VideoCutEngine.baseName(item.url))_水印.mp4")
                await MainActor.run { [weak self] in
                    self?.statusText = LF("正在加水印 %@/%@：%@", String(i + 1), String(snapshot.count), item.name)
                }
                let base = done
                let r = VideoCutEngine.runWatermark(url: item.url, outURL: out, config: config, info: info, token: tok) { p in
                    Task { @MainActor [weak self] in
                        self?.setProgress((base + p * max(1, info.duration)) / max(total, 0.1))
                    }
                }
                if r.ok {
                    outs.append(out)
                    done += max(1, info.duration)
                } else if !r.cancelled {
                    errs.append("\(item.name)：\(VideoCutEngine.shortError(r.log))")
                }
            }
            let cancelled = tok.isCancelled
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.endWork()
                self.results = outs
                if cancelled {
                    self.statusText = outs.isEmpty ? L("已停止，未生成文件") : LF("已停止 · 已生成 %@ 个", String(outs.count))
                } else if !errs.isEmpty {
                    self.statusText = LF("完成，%@ 个失败", String(errs.count))
                    self.errorMessage = errs.joined(separator: "\n")
                } else {
                    self.statusText = LF("完成 · 加水印 %@ 个视频", String(outs.count))
                }
                if let u = outs.first {
                    if !cancelled { self.progress = 1 }
                    self.lastOutputURL = u
                    self.lastOutputDetail = LF("水印 · %@ · %@", L(config.position.rawValue), L(config.kind.rawValue))
                    NSWorkspace.shared.activateFileViewerSelecting([u])
                }
            }
        }
    }

    // MARK: review

    private func startReview() {
        guard !items.isEmpty else {
            errorMessage = L("请先把要发的视频拖进来")
            return
        }
        let tok = beginWork(L("准备检查…"))
        let snapshot = items
        reviewResults = []
        Task.detached(priority: .userInitiated) { [weak self] in
            var results: [CutReviewResult] = []
            for (i, item) in snapshot.enumerated() {
                if tok.isCancelled { break }
                await MainActor.run { [weak self] in
                    self?.statusText = LF("正在检查 %@/%@：%@", String(i + 1), String(snapshot.count), item.name)
                    self?.progress = Double(i) / Double(max(1, snapshot.count))
                }
                let r = VideoCutEngine.review(url: item.url, token: tok)
                results.append(r)
            }
            let cancelled = tok.isCancelled
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.endWork()
                self.reviewResults = results
                if cancelled {
                    self.statusText = L("已停止")
                } else {
                    self.progress = 1
                    self.statusText = LF("检查完成 · %@ 个文件", String(results.count))
                }
            }
        }
    }

    func fixVolume(for result: CutReviewResult) {
        guard !isWorking else { return }
        let tok = beginWork(L("正在调整音量…"))
        let out = VideoCutEngine.uniqueURL(VideoCutEngine.outputBase, "\(VideoCutEngine.baseName(result.url))_已调音量.mp4")
        Task.detached(priority: .userInitiated) { [weak self] in
            let r = VideoCutEngine.runFixVolume(url: result.url, outURL: out, duration: result.duration, target: -16,
                                                token: tok) { p in
                Task { @MainActor [weak self] in
                    self?.setProgress(p)
                    self?.statusText = L("正在调整音量…")
                }
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.endWork()
                if r.ok {
                    self.progress = 1
                    self.statusText = LF("完成 · 已另存 %@", out.lastPathComponent)
                    self.results = [out]
                    self.lastOutputURL = out
                    self.lastOutputDetail = L("调音量") + " · -16 LUFS"
                    NSWorkspace.shared.activateFileViewerSelecting([out])
                } else if r.cancelled {
                    self.statusText = L("已停止")
                } else {
                    self.errorMessage = LF("调整音量失败：%@", VideoCutEngine.shortError(r.log))
                    self.statusText = ""
                }
            }
        }
    }

    // MARK: demo

    func loadDemo() {
        module = .filter
        if let sample = Bundle.main.url(forResource: "cut-demo", withExtension: "mp4") {
            items = [CutItem(url: sample)]
        }
        filterMode = .refined
    }
}
