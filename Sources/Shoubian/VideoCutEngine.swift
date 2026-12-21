import Foundation
import AppKit
import Speech
import CFNetwork

// MARK: - Models

enum CutFilterMode: String, CaseIterable, Identifiable {
    case steady = "稳健"
    case refined = "精炼"
    case compact = "紧凑"

    var id: String { rawValue }

    /// 短于这个时长的空白不剪（秒）。
    var minSilence: Double {
        switch self {
        case .steady: return 0.80
        case .refined: return 0.25
        case .compact: return 0.15
        }
    }

    var keepHead: Double {
        switch self {
        case .steady: return 0.07
        case .refined: return 0.05
        case .compact: return 0.04
        }
    }

    var keepTail: Double { keepHead }

    var noteText: String {
        switch self {
        case .steady: return "只剪 0.8 秒以上的长停顿，适合网课、演示"
        case .refined: return "剪掉 0.25 秒以上的停顿，适合口播、访谈"
        case .compact: return "剪掉 0.15 秒以上的停顿，节奏更快"
        }
    }
}

enum CutSplitMode: String, CaseIterable, Identifiable {
    case byDuration = "按时长"
    case byShot = "按镜头"
    var id: String { rawValue }
}

enum CutConvertTarget: String, CaseIterable, Identifiable {
    case mp4 = "转成 MP4"
    case m4a = "提取 M4A"
    case mp3 = "提取 MP3"
    var id: String { rawValue }

    var ext: String {
        switch self {
        case .mp4: return "mp4"
        case .m4a: return "m4a"
        case .mp3: return "mp3"
        }
    }

    var note: String {
        switch self {
        case .mp4: return "H.264 + AAC，保留原分辨率，剪映 / 平台都能用"
        case .m4a: return "AAC 192 kbps，体积小，适合存档"
        case .mp3: return "MP3 192 kbps，通用音频格式"
        }
    }

    var icon: String {
        switch self {
        case .mp4: return "film"
        case .m4a: return "waveform"
        case .mp3: return "music.note"
        }
    }
}

struct CutMediaInfo {
    var duration: Double = 0
    var width: Int = 0
    var height: Int = 0
    var fps: Double = 0
    var bitrate: Int = 0
    var hasVideo: Bool = false
    var hasAudio: Bool = false
    var tags: [String: String] = [:]
}

struct CutSegment: Equatable {
    var start: Double
    var end: Double
    var length: Double { max(0, end - start) }
}

struct PauseAnalysis: Equatable {
    var duration: Double = 0
    var speechDb: Double = 0
    var blankDb: Double = 0
    var canCut: Bool = false
    var note: String = ""
    var segments: [CutSegment] = []
    var keptDuration: Double = 0
    var removedDuration: Double { max(0, duration - keptDuration) }
}

struct CutRunResult {
    var code: Int32
    var log: String
    var cancelled: Bool
    var ok: Bool { code == 0 && !cancelled }
}

final class CutCancelToken {
    private let lock = NSLock()
    private var cancelled = false
    private var process: Process?

    func register(_ p: Process) {
        lock.lock()
        process = p
        let c = cancelled
        lock.unlock()
        if c { p.terminate() }
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let p = process
        lock.unlock()
        if let p, p.isRunning { p.terminate() }
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

final class SpeechJob {
    private let lock = NSLock()
    private var task: SFSpeechRecognitionTask?
    private var process: Process?
    private var cancelledFlag = false

    var cancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelledFlag
    }

    func setTask(_ t: SFSpeechRecognitionTask?) {
        lock.lock()
        task = t
        let c = cancelledFlag
        lock.unlock()
        if c { t?.cancel() }
    }

    func setProcess(_ p: Process?) {
        lock.lock()
        process = p
        let c = cancelledFlag
        lock.unlock()
        if c, let p, p.isRunning { p.terminate() }
    }

    func cancel() {
        lock.lock()
        cancelledFlag = true
        let t = task
        let p = process
        lock.unlock()
        t?.cancel()
        if p?.isRunning == true { p?.terminate() }
    }
}

struct CutMessageError: Error {
    let message: String
}

struct CutReviewIssue: Identifiable {
    let id = UUID()
    let level: String      // "注意" | "提示"
    let title: String
    let detail: String
}

// MARK: - Subtitle / watermark models

struct CutSubtitleEntry: Equatable, Identifiable {
    var id = UUID()
    var start: Double
    var end: Double
    var text: String
}

enum CutSubtitleSize: String, CaseIterable, Identifiable {
    case small = "小"
    case medium = "中"
    case large = "大"
    var id: String { rawValue }

    var factor: Double {
        switch self {
        case .small: return 0.045
        case .medium: return 0.060
        case .large: return 0.078
        }
    }
}

enum CutWatermarkKind: String, CaseIterable, Identifiable {
    case text = "文字"
    case image = "图片"
    var id: String { rawValue }
}

enum CutSpeechLanguage: String, CaseIterable, Identifiable {
    case chinese = "中文"
    case english = "English"
    case japanese = "日本語"
    case korean = "한국어"
    var id: String { rawValue }

    var locale: String {
        switch self {
        case .chinese: return "zh-CN"
        case .english: return "en-US"
        case .japanese: return "ja-JP"
        case .korean: return "ko-KR"
        }
    }

    /// True when this Mac has the offline dictation asset; otherwise Apple's server recognition is used (needs network).
    var isOnDevice: Bool {
        SFSpeechRecognizer(locale: Locale(identifier: locale))?.supportsOnDeviceRecognition ?? false
    }

    /// Whisper language code used by mlx_whisper.
    var whisperCode: String {
        switch self {
        case .chinese: return "zh"
        case .english: return "en"
        case .japanese: return "ja"
        case .korean: return "ko"
        }
    }
}

enum CutTranslateTarget: String, CaseIterable, Identifiable {
    case none = "不翻译"
    case chinese = "中文"
    case english = "English"
    case japanese = "日本語"
    case korean = "한국어"
    var id: String { rawValue }

    var code: String? {
        switch self {
        case .none: return nil
        case .chinese: return "zh-CN"
        case .english: return "en"
        case .japanese: return "ja"
        case .korean: return "ko"
        }
    }
}

enum CutWatermarkSize: String, CaseIterable, Identifiable {
    case small = "小"
    case medium = "中"
    case large = "大"
    var id: String { rawValue }

    var factor: Double {
        switch self {
        case .small: return 0.040
        case .medium: return 0.055
        case .large: return 0.075
        }
    }
}

enum CutWatermarkPosition: String, CaseIterable, Identifiable {
    case topLeft = "左上"
    case topRight = "右上"
    case center = "居中"
    case bottomLeft = "左下"
    case bottomRight = "右下"
    var id: String { rawValue }
}

struct CutWatermarkConfig {
    var kind: CutWatermarkKind = .text
    var text: String = "@手边"
    var size: CutWatermarkSize = .medium
    var opacity: Double = 0.6
    var lightText: Bool = true
    var position: CutWatermarkPosition = .bottomRight
    var imageURL: URL?
    var imageScale: Double = 0.22
}

struct CutReviewResult: Identifiable {
    let id = UUID()
    var url: URL
    var name: String
    var duration: Double
    var width: Int
    var height: Int
    var verdict: String
    var issues: [CutReviewIssue]
    var loudness: Double?
    var canFixVolume: Bool
}

// MARK: - Engine (system ffmpeg / ffprobe)

enum VideoCutEngine {
    static let videoExtensions: Set<String> = [
        "mp4", "mov", "m4v", "mkv", "avi", "webm", "flv", "wmv", "ts", "mts", "m2ts", "mpg", "mpeg", "3gp"
    ]
    static let audioExtensions: Set<String> = ["mp3", "wav", "m4a", "aac", "flac", "ogg", "opus"]

    static func isVideoURL(_ url: URL) -> Bool {
        videoExtensions.contains(url.pathExtension.lowercased())
    }

    static func isAudioURL(_ url: URL) -> Bool {
        audioExtensions.contains(url.pathExtension.lowercased())
    }

    static let outputBase: URL = {
        let d = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads")
        return d.appendingPathComponent("视频快剪", isDirectory: true)
    }()

    static func ensureOutputDir() {
        try? FileManager.default.createDirectory(at: outputBase, withIntermediateDirectories: true)
    }

    static func timestampString() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MMdd_HHmmss"
        return f.string(from: Date())
    }

    static func baseName(_ url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
    }

    /// 不覆盖已有文件：重名时自动加 _1、_2。
    static func uniqueURL(_ dir: URL, _ name: String) -> URL {
        var url = dir.appendingPathComponent(name)
        let ext = url.pathExtension
        let base = url.deletingPathExtension().lastPathComponent
        var n = 1
        while FileManager.default.fileExists(atPath: url.path) {
            let candidate = ext.isEmpty ? "\(base)_\(n)" : "\(base)_\(n).\(ext)"
            url = dir.appendingPathComponent(candidate)
            n += 1
        }
        return url
    }

    // MARK: tool locations

    static func locate(_ name: String) -> String? {
        if let res = Bundle.main.resourceURL {
            let p = res.appendingPathComponent("bin/\(name)").path
            if FileManager.default.isExecutableFile(atPath: p) { return p }
        }
        let candidates = ["/opt/homebrew/bin/\(name)", "/usr/local/bin/\(name)", "/usr/bin/\(name)"]
        for p in candidates where FileManager.default.isExecutableFile(atPath: p) {
            return p
        }
        return nil
    }

    static var ffmpegPath: String? { locate("ffmpeg") }
    static var ffprobePath: String? { locate("ffprobe") }
    static var hasFFmpeg: Bool { ffmpegPath != nil }

    // MARK: low-level process helpers

    private static func runTool(_ executable: String, _ args: [String], timeout: TimeInterval = 60) -> (code: Int32, out: String, err: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: executable)
        p.arguments = args
        let outPipe = Pipe()
        let errPipe = Pipe()
        p.standardOutput = outPipe
        p.standardError = errPipe
        p.standardInput = FileHandle.nullDevice
        var errData = Data()
        let lock = NSLock()
        errPipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            lock.lock(); errData.append(d); lock.unlock()
        }
        do {
            try p.run()
        } catch {
            return (-1, "", "无法启动 \(URL(fileURLWithPath: executable).lastPathComponent)：\(error.localizedDescription)")
        }
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        errPipe.fileHandleForReading.readabilityHandler = nil
        let rest = errPipe.fileHandleForReading.readDataToEndOfFile()
        lock.lock()
        errData.append(rest)
        let err = String(data: errData, encoding: .utf8) ?? ""
        lock.unlock()
        return (p.terminationStatus, String(data: outData, encoding: .utf8) ?? "", err)
    }

    private static func runToolData(_ executable: String, _ args: [String]) -> Data? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: executable)
        p.arguments = args
        let outPipe = Pipe()
        let errPipe = Pipe()
        p.standardOutput = outPipe
        p.standardError = errPipe
        p.standardInput = FileHandle.nullDevice
        do {
            try p.run()
        } catch {
            return nil
        }
        // Drain stderr concurrently so the child never blocks on a full pipe.
        var errSink = Data()
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .utility).async {
            errSink = errPipe.fileHandleForReading.readDataToEndOfFile()
            done.signal()
        }
        let data = outPipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        done.wait()
        _ = errSink
        return p.terminationStatus == 0 ? data : nil
    }

    /// Run ffmpeg with progress parsing (`out_time_us`).
    static func runFFmpeg(_ args: [String], total: Double, token: CutCancelToken?, onProgress: ((Double) -> Void)? = nil) -> CutRunResult {
        guard let ff = ffmpegPath else {
            return CutRunResult(code: -1, log: "找不到 ffmpeg，请先安装 ffmpeg（brew install ffmpeg）", cancelled: false)
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: ff)
        var fullArgs = ["-hide_banner", "-nostdin", "-y"]
        fullArgs.append(contentsOf: args)
        p.arguments = fullArgs
        let outPipe = Pipe()
        let errPipe = Pipe()
        p.standardOutput = outPipe
        p.standardError = errPipe
        p.standardInput = FileHandle.nullDevice

        var errData = Data()
        let lock = NSLock()
        errPipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            lock.lock(); errData.append(d); lock.unlock()
        }
        var buffer = ""
        outPipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            guard let s = String(data: d, encoding: .utf8) else { return }
            buffer += s
            while let nl = buffer.firstIndex(of: "\n") {
                let line = String(buffer[..<nl]).trimmingCharacters(in: .whitespaces)
                buffer = String(buffer[buffer.index(after: nl)...])
                if line.hasPrefix("out_time_us=") || line.hasPrefix("out_time_ms="),
                   let v = Double(line.split(separator: "=").last ?? ""), total > 0 {
                    onProgress?(max(0, min(1, v / 1_000_000.0 / total)))
                }
            }
        }
        do {
            try p.run()
        } catch {
            return CutRunResult(code: -1, log: "无法启动 ffmpeg：\(error.localizedDescription)", cancelled: false)
        }
        token?.register(p)
        p.waitUntilExit()
        outPipe.fileHandleForReading.readabilityHandler = nil
        errPipe.fileHandleForReading.readabilityHandler = nil
        let tail = errPipe.fileHandleForReading.readDataToEndOfFile()
        lock.lock()
        errData.append(tail)
        let log = String(data: errData, encoding: .utf8) ?? ""
        lock.unlock()
        let cancelled = token?.isCancelled ?? false
        return CutRunResult(code: p.terminationStatus, log: log, cancelled: cancelled)
    }

    /// Extract the last lines of an ffmpeg error log for the UI.
    static func shortError(_ log: String) -> String {
        let lines = log.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let meaningful = lines.filter { $0.contains("Error") || $0.contains("error") || $0.contains("Invalid") || $0.contains("No such") || $0.contains("failed") || $0.contains("Permission") || $0.contains("does not contain") }
        if let last = meaningful.last { return last }
        return lines.last ?? "处理失败"
    }

    // MARK: probe

    static func probe(_ url: URL) -> CutMediaInfo? {
        guard let fp = ffprobePath else { return nil }
        let r = runTool(fp, ["-v", "error", "-print_format", "json", "-show_format", "-show_streams", url.path])
        guard r.code == 0, let data = r.out.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        var info = CutMediaInfo()
        let format = obj["format"] as? [String: Any] ?? [:]
        var tags: [String: String] = [:]
        for (k, v) in (format["tags"] as? [String: Any] ?? [:]) {
            tags[k.lowercased()] = "\(v)"
        }
        if let streams = obj["streams"] as? [[String: Any]] {
            for s in streams {
                let type = s["codec_type"] as? String ?? ""
                if type == "video" && !info.hasVideo {
                    let disp = s["disposition"] as? [String: Any] ?? [:]
                    if (disp["attached_pic"] as? Int ?? 0) == 1 { continue }
                    info.hasVideo = true
                    info.width = Int(s["width"] as? Int ?? Int(s["width"] as? String ?? "0") ?? 0)
                    info.height = Int(s["height"] as? Int ?? Int(s["height"] as? String ?? "0") ?? 0)
                    info.fps = parseFraction(s["avg_frame_rate"] as? String) ?? parseFraction(s["r_frame_rate"] as? String) ?? 0
                    if let sd = s["side_data_list"] as? [[String: Any]] {
                        for d in sd {
                            if let rot = d["rotation"] as? Double, abs(rot) == 90 || abs(rot) == 270 {
                                swap(&info.width, &info.height)
                            }
                        }
                    }
                    for (k, v) in (s["tags"] as? [String: Any] ?? [:]) {
                        tags[k.lowercased()] = "\(v)"
                    }
                } else if type == "audio" {
                    info.hasAudio = true
                }
            }
        }
        info.tags = tags
        if let d = Double("\(format["duration"] ?? "")") {
            info.duration = d
        } else {
            info.duration = 0
        }
        if let br = Int("\(format["bit_rate"] ?? "")") {
            info.bitrate = br
        }
        if info.duration <= 0 {
            // fall back to stream durations
            if let streams = obj["streams"] as? [[String: Any]] {
                for s in streams {
                    if let d = Double("\(s["duration"] ?? "")"), d > info.duration { info.duration = d }
                }
            }
        }
        return info
    }

    private static func parseFraction(_ s: String?) -> Double? {
        guard let s, !s.isEmpty else { return nil }
        let parts = s.split(separator: "/")
        if parts.count == 2, let a = Double(parts[0]), let b = Double(parts[1]), b != 0 {
            return a / b
        }
        return Double(s)
    }

    static func collectVideos(in folder: URL, recursive: Bool = false) -> [URL] {
        var result: [URL] = []
        let fm = FileManager.default
        if recursive {
            if let e = fm.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
                for case let u as URL in e where isVideoURL(u) {
                    result.append(u)
                }
            }
        } else if let items = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
            result = items.filter { isVideoURL($0) }
        }
        return result.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    // MARK: pause analysis

    /// Decode the audio to 16 kHz mono s16le and compute one dB level per 20 ms frame.
    static func decodeLevels(_ url: URL, duration: Double) -> [Double]? {
        guard let ff = ffmpegPath else { return nil }
        let args = ["-v", "error", "-nostdin", "-i", url.path, "-vn", "-ac", "1", "-ar", "16000", "-f", "s16le", "-"]
        guard let data = runToolData(ff, args), data.count >= 640 else { return nil }
        let frameSamples = 320   // 20 ms @ 16 kHz
        let frameCount = data.count / 2 / frameSamples
        guard frameCount > 0 else { return nil }
        var levels = [Double](repeating: -100, count: frameCount)
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let samples = raw.bindMemory(to: Int16.self)
            for i in 0..<frameCount {
                let base = i * frameSamples
                var sum = 0.0
                for j in 0..<frameSamples {
                    let v = Double(samples[base + j]) / 32768.0
                    sum += v * v
                }
                let rms = sqrt(sum / Double(frameSamples))
                levels[i] = 20 * log10(max(rms, 1e-5))
            }
        }
        let totalFrames = Int(ceil(max(duration, 0.02) / 0.02))
        if totalFrames > levels.count {
            levels.append(contentsOf: [Double](repeating: -100, count: totalFrames - levels.count))
        } else if totalFrames > 0 && totalFrames < levels.count {
            levels = Array(levels.prefix(totalFrames))
        }
        return levels
    }

    /// Pure rule: decide what to cut from per-frame dB levels. Kept for offline self-tests.
    static func analyzeLevels(_ rawLevels: [Double], duration: Double, mode: CutFilterMode) -> PauseAnalysis {
        var result = PauseAnalysis()
        result.duration = duration
        let frame = 0.02
        guard !rawLevels.isEmpty, duration > 0.05 else {
            result.note = "没有可分析的声音"
            result.keptDuration = 0
            return result
        }
        let sorted = rawLevels.sorted()
        let p95 = sorted[min(sorted.count - 1, max(0, Int(Double(sorted.count - 1) * 0.95)))]
        let p5 = sorted[min(sorted.count - 1, max(0, Int(Double(sorted.count - 1) * 0.05)))]
        result.speechDb = p95
        result.blankDb = p5
        if p95 - p5 < 15 {
            result.note = "说话和空白声差不多，分不出停顿（可先降噪）"
            result.keptDuration = duration
            return result
        }
        let threshold = p95 - 18.0
        // Silence runs (frame indices, end exclusive).
        var runs: [(Int, Int)] = []
        var runStart: Int?
        for (i, db) in rawLevels.enumerated() {
            if db < threshold {
                if runStart == nil { runStart = i }
            } else if let s = runStart {
                runs.append((s, i))
                runStart = nil
            }
        }
        if let s = runStart { runs.append((s, rawLevels.count)) }

        var segments: [CutSegment] = []
        var cursor = 0.0
        for (s, e) in runs {
            var start = Double(s) * frame
            var end = Double(e) * frame
            if end > duration { end = duration }
            if start >= duration { break }
            if end - start < mode.minSilence { continue }
            let cutStart = start + mode.keepHead
            let cutEnd = end - mode.keepTail
            if cutEnd - cutStart < 0.05 { continue }
            start = cutStart
            if start - cursor > 0.03 {
                segments.append(CutSegment(start: cursor, end: min(start, duration)))
            }
            cursor = max(cursor, cutEnd)
        }
        if duration - cursor > 0.03 {
            segments.append(CutSegment(start: cursor, end: duration))
        }
        let kept = segments.reduce(0.0) { $0 + $1.length }
        if segments.isEmpty || kept < 0.1 {
            result.note = "几乎全是停顿，没有可保留的内容"
            result.keptDuration = duration
            result.segments = []
            return result
        }
        if duration - kept < 0.08 {
            result.note = "几乎没有停顿，无需处理"
            result.keptDuration = duration
            result.segments = [CutSegment(start: 0, end: duration)]
            result.canCut = false
            return result
        }
        result.segments = segments
        result.keptDuration = kept
        result.canCut = true
        return result
    }

    static func analyzeAllModes(url: URL, duration: Double) -> [CutFilterMode: PauseAnalysis] {
        guard let levels = decodeLevels(url, duration: duration) else {
            var dict: [CutFilterMode: PauseAnalysis] = [:]
            for m in CutFilterMode.allCases {
                var r = PauseAnalysis()
                r.duration = duration
                r.note = "读取音频失败"
                r.keptDuration = duration
                dict[m] = r
            }
            return dict
        }
        var dict: [CutFilterMode: PauseAnalysis] = [:]
        for m in CutFilterMode.allCases {
            dict[m] = analyzeLevels(levels, duration: duration, mode: m)
        }
        return dict
    }

    // MARK: filter export

    private static func fmt(_ v: Double) -> String {
        String(format: "%.3f", v)
    }

    static func filterScript(segments: [CutSegment], hasAudio: Bool) -> String {
        var lines: [String] = []
        var concatInputs = ""
        for (i, seg) in segments.enumerated() {
            let s = fmt(seg.start)
            let e = fmt(seg.end)
            let len = seg.length
            lines.append("[0:v]trim=start=\(s):end=\(e),setpts=PTS-STARTPTS[v\(i)];")
            if hasAudio {
                let fade = min(0.008, max(0.002, len / 6))
                let f = String(format: "%.3f", fade)
                let outStart = String(format: "%.3f", max(0, len - fade))
                lines.append("[0:a]atrim=start=\(s):end=\(e),asetpts=PTS-STARTPTS,afade=t=in:st=0:d=\(f),afade=t=out:st=\(outStart):d=\(f)[a\(i)];")
                concatInputs += "[v\(i)][a\(i)]"
            } else {
                concatInputs += "[v\(i)]"
            }
        }
        if hasAudio {
            lines.append("\(concatInputs)concat=n=\(segments.count):v=1:a=1[v][a]")
        } else {
            lines.append("\(concatInputs)concat=n=\(segments.count):v=1:a=0[v]")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func runFilter(url: URL, mode: CutFilterMode, analysis: PauseAnalysis, outURL: URL, hasAudio: Bool,
                          token: CutCancelToken?, onProgress: ((Double) -> Void)? = nil) -> CutRunResult {
        guard !analysis.segments.isEmpty else {
            return CutRunResult(code: -1, log: analysis.note.isEmpty ? "没有可剪的停顿" : analysis.note, cancelled: false)
        }
        let script = filterScript(segments: analysis.segments, hasAudio: hasAudio)
        let scriptURL = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-cut-\(UUID().uuidString).txt")
        do {
            try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        } catch {
            return CutRunResult(code: -1, log: "无法写入滤镜脚本：\(error.localizedDescription)", cancelled: false)
        }
        defer { try? FileManager.default.removeItem(at: scriptURL) }
        var args: [String] = ["-i", url.path, "-progress", "pipe:1", "-nostats", "-filter_complex_script", scriptURL.path]
        if hasAudio {
            args += ["-map", "[v]", "-map", "[a]", "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
                     "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", outURL.path]
        } else {
            args += ["-map", "[v]", "-an", "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
                     "-movflags", "+faststart", outURL.path]
        }
        return runFFmpeg(args, total: analysis.keptDuration, token: token, onProgress: onProgress)
    }

    // MARK: split

    static func detectShotTimes(url: URL) -> [Double] {
        guard let ff = ffmpegPath else { return [] }
        let r = runTool(ff, ["-hide_banner", "-nostdin", "-i", url.path, "-an", "-sn", "-dn",
                             "-vf", "select='gt(scene,0.35)',showinfo", "-f", "null", "-"], timeout: 300)
        let log = r.err
        var times: [Double] = []
        let regex = try? NSRegularExpression(pattern: "pts_time:([0-9]+(?:\\.[0-9]+)?)")
        let ns = log as NSString
        if let regex {
            for m in regex.matches(in: log, range: NSRange(location: 0, length: ns.length)) {
                if m.numberOfRanges > 1, let t = Double(ns.substring(with: m.range(at: 1))) {
                    if t > 0.3 { times.append(t) }
                }
            }
        }
        var dedup: [Double] = []
        for t in times.sorted() {
            if let last = dedup.last, t - last < 0.35 { continue }
            dedup.append(t)
        }
        return dedup
    }

    static func splitSegments(duration: Double, mode: CutSplitMode, seconds: Double, shots: [Double]) -> [CutSegment] {
        guard duration > 0 else { return [] }
        var cuts: [Double] = [0]
        if mode == .byDuration {
            let step = max(1.0, seconds)
            var t = step
            while t < duration - 0.2 {
                cuts.append(t)
                t += step
            }
        } else {
            for s in shots where s > 0.5 && s < duration - 0.3 {
                if s - (cuts.last ?? 0) >= 0.5 { cuts.append(s) }
            }
        }
        cuts.append(duration)
        var result: [CutSegment] = []
        for i in 0..<(cuts.count - 1) {
            let a = cuts[i], b = cuts[i + 1]
            if b - a > 0.05 { result.append(CutSegment(start: a, end: b)) }
        }
        return result
    }

    static func runSplit(url: URL, segments: [CutSegment], outDir: URL, prefix: String, hasAudio: Bool,
                         token: CutCancelToken?, overall: ((Double) -> Void)? = nil,
                         perFile: ((Int, Int) -> Void)? = nil) -> (urls: [URL], error: String?, cancelled: Bool) {
        guard !segments.isEmpty else { return ([], "没有可分割的片段", false) }
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        let total = segments.reduce(0.0) { $0 + $1.length }
        var done = 0.0
        var urls: [URL] = []
        let digits = max(2, String(segments.count).count)
        for (i, seg) in segments.enumerated() {
            if token?.isCancelled == true { return (urls, nil, true) }
            perFile?(i + 1, segments.count)
            let name = String(format: "%@_%0\(digits)d.mp4", prefix, i + 1)
            let out = uniqueURL(outDir, name)
            var args: [String] = ["-ss", fmt(seg.start), "-t", fmt(seg.length), "-i", url.path,
                                 "-map", "0:v:0"]
            if hasAudio { args += ["-map", "0:a:0?"] }
            args += ["-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p"]
            if hasAudio { args += ["-c:a", "aac", "-b:a", "192k"] } else { args += ["-an"] }
            args += ["-movflags", "+faststart", "-progress", "pipe:1", "-nostats", out.path]
            let base = done
            let r = runFFmpeg(args, total: seg.length, token: token) { p in
                overall?((base + p * seg.length) / max(total, 0.1))
            }
            if !r.ok {
                let msg = r.cancelled ? "已停止" : shortError(r.log)
                return (urls, "第 \(i + 1) 段生成失败：\(msg)", r.cancelled)
            }
            urls.append(out)
            done += seg.length
            overall?(min(1, done / max(total, 0.1)))
        }
        return (urls, nil, false)
    }

    // MARK: montage

    static func planMontage(files: [(URL, Double)], target: Double, random: Bool) -> [(url: URL, start: Double, length: Double)] {
        guard target > 0.1, !files.isEmpty else { return [] }
        var plan: [(url: URL, start: Double, length: Double)] = []
        var remaining = target
        var pool: [(URL, Double)] = []
        for f in files where f.1 > 0.5 { pool.append(f) }
        if pool.isEmpty { return [] }
        if random { pool.shuffle() }
        var idx = 0
        var guardCount = 0
        while remaining > 0.06 && guardCount < 500 {
            guardCount += 1
            let (url, dur) = pool[idx % pool.count]
            idx += 1
            if idx % pool.count == 0 && random { pool.shuffle() }
            var take = min(remaining, dur)
            var start = 0.0
            if random {
                take = min(remaining, dur, Double.random(in: 3.0...7.0))
                if take < 0.6 { take = min(remaining, dur) }
                if dur > take { start = Double.random(in: 0...(dur - take)) }
            }
            if take < 0.08 { continue }
            plan.append((url, start, take))
            remaining -= take
        }
        return plan
    }

    static func runMontage(folder: URL, target: Double, random: Bool, mute: Bool,
                           token: CutCancelToken?, onProgress: ((Double) -> Void)? = nil) -> (url: URL?, error: String?, cancelled: Bool) {
        let videos = collectVideos(in: folder)
        guard !videos.isEmpty else { return (nil, "文件夹里没有找到视频文件", false) }
        var files: [(URL, Double)] = []
        for v in videos {
            if token?.isCancelled == true { return (nil, nil, true) }
            if let info = probe(v), info.hasVideo, info.duration > 0.5 {
                files.append((v, info.duration))
            }
        }
        guard !files.isEmpty else { return (nil, "素材读不出时长", false) }
        let totalDur = files.reduce(0.0) { $0 + $1.1 }
        guard totalDur >= target * 0.5 else {
            return (nil, "素材总时长不足（约 \(String(format: "%.0f", totalDur)) 秒），无法拼出 \(String(format: "%.0f", target)) 秒", false)
        }
        let plan = planMontage(files: files, target: target, random: random)
        guard !plan.isEmpty else { return (nil, "无法规划混剪片段", false) }
        let firstInfo = probe(plan[0].url)
        let rawW = max(2, firstInfo?.width ?? 1280)
        let rawH = max(2, firstInfo?.height ?? 720)
        let longest = max(rawW, rawH)
        let scale = longest > 1920 ? 1920.0 / Double(longest) : 1.0
        var outW = max(2, Int(Double(rawW) * scale) / 2 * 2)
        var outH = max(2, Int(Double(rawH) * scale) / 2 * 2)
        if outW < 2 { outW = 2 }
        if outH < 2 { outH = 2 }

        // Build inputs, adding silence for clips without audio.
        var args: [String] = []
        var inputIndex = 0
        var videoLabels: [String] = []
        var audioLabels: [String] = []
        var scriptLines: [String] = []
        for (i, clip) in plan.enumerated() {
            let info = probe(clip.url)
            let hasAudio = info?.hasAudio ?? false
            args += ["-ss", fmt(clip.start), "-t", fmt(clip.length), "-i", clip.url.path]
            let vi = inputIndex
            inputIndex += 1
            scriptLines.append("[\(vi):v]scale=\(outW):\(outH):force_original_aspect_ratio=decrease,pad=\(outW):\(outH):(ow-iw)/2:(oh-ih)/2:color=black,fps=30,setsar=1,setpts=PTS-STARTPTS[v\(i)]")
            videoLabels.append("[v\(i)]")
            if !mute {
                if hasAudio {
                    scriptLines.append("[\(vi):a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,asetpts=PTS-STARTPTS[a\(i)]")
                    audioLabels.append("[a\(i)]")
                } else {
                    args += ["-f", "lavfi", "-t", fmt(clip.length), "-i", "anullsrc=channel_layout=stereo:sample_rate=48000"]
                    let ai = inputIndex
                    inputIndex += 1
                    scriptLines.append("[\(ai):a]atrim=duration=\(fmt(clip.length)),asetpts=PTS-STARTPTS[a\(i)]")
                    audioLabels.append("[a\(i)]")
                }
            }
        }
        if mute {
            scriptLines.append("\(videoLabels.joined())concat=n=\(plan.count):v=1:a=0[v]")
        } else {
            var seq = ""
            for i in 0..<plan.count { seq += "[v\(i)][a\(i)]" }
            scriptLines.append("\(seq)concat=n=\(plan.count):v=1:a=1[v][a]")
        }
        let scriptURL = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-montage-\(UUID().uuidString).txt")
        do {
            try (scriptLines.joined(separator: ";\n") + "\n").write(to: scriptURL, atomically: true, encoding: .utf8)
        } catch {
            return (nil, "无法写入滤镜脚本：\(error.localizedDescription)", false)
        }
        defer { try? FileManager.default.removeItem(at: scriptURL) }

        ensureOutputDir()
        let outURL = uniqueURL(outputBase, "混剪_\(timestampString()).mp4")
        args += ["-progress", "pipe:1", "-nostats", "-filter_complex_script", scriptURL.path, "-map", "[v]"]
        if !mute { args += ["-map", "[a]"] }
        args += ["-c:v", "libx264", "-preset", "veryfast", "-crf", "21", "-pix_fmt", "yuv420p"]
        if mute { args += ["-an"] } else { args += ["-c:a", "aac", "-b:a", "192k"] }
        args += ["-movflags", "+faststart", outURL.path]
        let r = runFFmpeg(args, total: target, token: token, onProgress: onProgress)
        if !r.ok {
            return (nil, r.cancelled ? "已停止" : shortError(r.log), r.cancelled)
        }
        return (outURL, nil, false)
    }

    // MARK: convert

    static func runConvert(url: URL, target: CutConvertTarget, outURL: URL, duration: Double, hasAudio: Bool,
                           token: CutCancelToken?, onProgress: ((Double) -> Void)? = nil) -> CutRunResult {
        var args: [String] = ["-i", url.path]
        switch target {
        case .mp4:
            args += ["-map", "0:v:0"]
            if hasAudio { args += ["-map", "0:a:0?"] }
            args += ["-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p"]
            if hasAudio { args += ["-c:a", "aac", "-b:a", "192k"] } else { args += ["-an"] }
            args += ["-movflags", "+faststart"]
        case .m4a:
            args += ["-vn", "-c:a", "aac", "-b:a", "192k"]
        case .mp3:
            args += ["-vn", "-c:a", "libmp3lame", "-b:a", "192k"]
        }
        args += ["-progress", "pipe:1", "-nostats", outURL.path]
        return runFFmpeg(args, total: duration, token: token, onProgress: onProgress)
    }

    // MARK: review

    static func review(url: URL, token: CutCancelToken? = nil) -> CutReviewResult {
        guard let info = probe(url) else {
            return CutReviewResult(url: url, name: url.lastPathComponent, duration: 0, width: 0, height: 0,
                                   verdict: "读不了这个文件", issues: [], loudness: nil, canFixVolume: false)
        }
        var issues: [CutReviewIssue] = []
        var canFix = false
        var loudness: Double?
        var peak: Double?
        var lra: Double?
        var silenceSegs: [(Double, Double)] = []

        if info.hasAudio, let ff = ffmpegPath {
            let r = runTool(ff, ["-hide_banner", "-nostdin", "-i", url.path, "-vn",
                                 "-af", "ebur128=peak=true,silencedetect=n=-40dB:d=2.5", "-f", "null", "-"], timeout: 600)
            let log = r.err
            if let i = lastDouble(in: log, pattern: "I:\\s*(-?[0-9]+(?:\\.[0-9]+)?)\\s*LUFS") { loudness = i }
            if let p = lastDouble(in: log, pattern: "Peak:\\s*(-?[0-9]+(?:\\.[0-9]+)?)\\s*dBFS") { peak = p }
            if let l = lastDouble(in: log, pattern: "LRA:\\s*([0-9]+(?:\\.[0-9]+)?)\\s*LU") { lra = l }
            silenceSegs = parseSilences(log)
            if let loudness {
                if loudness < -23 {
                    issues.append(CutReviewIssue(level: "注意", title: "声音偏小（\(String(format: "%.1f", loudness)) LUFS）", detail: "平台一般按 -16 LUFS 左右，声音太小容易被划走"))
                    canFix = true
                } else if loudness > -14 {
                    issues.append(CutReviewIssue(level: "注意", title: "声音偏响（\(String(format: "%.1f", loudness)) LUFS）", detail: "发出去可能被平台整体压小"))
                    canFix = true
                }
            }
            if let peak, peak > -1.0 {
                issues.append(CutReviewIssue(level: "注意", title: "峰值 \(String(format: "%.1f", peak)) dB，有爆音风险", detail: "平台转码后可能破音"))
            }
            if let lra, lra > 10 {
                issues.append(CutReviewIssue(level: "提示", title: "音量忽大忽小（响度范围 \(String(format: "%.0f", lra)) LU）", detail: "可以到「觅音」里做一次音量统一"))
            }
            for (s, e) in silenceSegs {
                if s < 0.6 && e - s > 2.5 {
                    issues.append(CutReviewIssue(level: "注意", title: "开头有 \(String(format: "%.1f", e - s)) 秒没有声音", detail: "前几秒最容易把人划走"))
                }
                if info.duration > 1, info.duration - e < 0.6 && e - s > 2.5 {
                    issues.append(CutReviewIssue(level: "注意", title: "结尾有 \(String(format: "%.1f", e - s)) 秒没有声音", detail: "结尾拖着一截静音"))
                }
            }
        }

        // head / tail picture check
        if info.hasVideo, let ff = ffmpegPath, info.duration > 1 {
            let edge = min(3.0, info.duration)
            let spots: [(String, Double)] = [("开头", 0), ("结尾", max(0, info.duration - edge))]
            for (label, start) in spots {
                let r = runTool(ff, ["-hide_banner", "-nostdin", "-ss", fmt(start), "-t", fmt(edge), "-i", url.path, "-an",
                                     "-vf", "blackdetect=d=0.3:pix_th=0.10,freezedetect=n=-60dB:d=0.6", "-f", "null", "-"], timeout: 120)
                if r.err.contains("black_start") {
                    issues.append(CutReviewIssue(level: "注意", title: "\(label)有黑屏", detail: "开头 / 结尾黑屏容易被平台判成无效画面"))
                }
                if r.err.contains("freeze_start") {
                    issues.append(CutReviewIssue(level: "提示", title: "\(label)画面定住不动", detail: "检查一下是不是传错了或者导出卡住"))
                }
            }
        }

        // picture quality
        if info.hasVideo, info.width > 0, info.height > 0 {
            let shortSide = min(info.width, info.height)
            if shortSide < 720 {
                issues.append(CutReviewIssue(level: "提示", title: "画面偏小（\(info.width)×\(info.height)）", detail: "平台会压到 720p 以下，清楚度差一些"))
            } else if info.bitrate > 0 {
                let mbps = Double(info.bitrate) / 1_000_000
                let high = shortSide >= 1080
                if high && mbps < 2.5 {
                    issues.append(CutReviewIssue(level: "提示", title: "码率偏低（\(String(format: "%.1f", mbps)) Mbps）", detail: "1080p 建议 2.5 Mbps 以上"))
                } else if !high && mbps < 1.5 {
                    issues.append(CutReviewIssue(level: "提示", title: "码率偏低（\(String(format: "%.1f", mbps)) Mbps）", detail: "720p 建议 1.5 Mbps 以上"))
                }
            }
        }

        // file metadata
        let tagText = info.tags.map { "\($0.key)=\($0.value)" }.joined(separator: " ").lowercased()
        if tagText.contains("location") {
            issues.append(CutReviewIssue(level: "提示", title: "文件里带着拍摄地点", detail: "发布前可以到「转换」重新导出一遍去掉元数据"))
        }
        if tagText.contains("vid:v") || tagText.contains("douyin") {
            issues.append(CutReviewIssue(level: "提示", title: "文件里带着平台视频编号", detail: "抖音下载的文件常见，一般不影响发布"))
        }

        let attention = issues.filter { $0.level == "注意" }.count
        let verdict = attention > 0 ? "要你看 \(attention) 处" : "可以发"
        return CutReviewResult(url: url, name: url.lastPathComponent, duration: info.duration,
                               width: info.width, height: info.height, verdict: verdict, issues: issues,
                               loudness: loudness, canFixVolume: canFix)
    }

    private static func lastDouble(in text: String, pattern: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard let m = matches.last, m.numberOfRanges > 1 else { return nil }
        return Double(ns.substring(with: m.range(at: 1)))
    }

    private static func parseSilences(_ log: String) -> [(Double, Double)] {
        var starts: [Double] = []
        var segs: [(Double, Double)] = []
        guard let regex = try? NSRegularExpression(pattern: "silence_(start|end):\\s*(-?[0-9]+(?:\\.[0-9]+)?)") else { return [] }
        let ns = log as NSString
        for m in regex.matches(in: log, range: NSRange(location: 0, length: ns.length)) {
            guard m.numberOfRanges > 2 else { continue }
            let kind = ns.substring(with: m.range(at: 1))
            let v = Double(ns.substring(with: m.range(at: 2))) ?? 0
            if kind == "start" {
                starts.append(v)
            } else if let s = starts.popLast() {
                segs.append((s, v))
            }
        }
        return segs
    }

    static func runFixVolume(url: URL, outURL: URL, duration: Double, target: Double?,
                             token: CutCancelToken?, onProgress: ((Double) -> Void)? = nil) -> CutRunResult {
        let args = ["-i", url.path, "-map", "0:v:0?", "-map", "0:a:0", "-c:v", "copy",
                    "-af", "loudnorm=I=-16:TP=-1.5:LRA=11", "-c:a", "aac", "-b:a", "192k",
                    "-movflags", "+faststart", "-progress", "pipe:1", "-nostats", outURL.path]
        return runFFmpeg(args, total: duration, token: token, onProgress: onProgress)
    }

    // MARK: subtitles (SRT / ASS / burn-in)

    private static func fmt2(_ v: Double) -> String { String(format: "%.2f", v) }

    static func srtTime(_ s: Double) -> String {
        let ms = max(0, Int((s * 1000).rounded()))
        let h = ms / 3_600_000
        let m = (ms % 3_600_000) / 60_000
        let sec = (ms % 60_000) / 1000
        let milli = ms % 1000
        return String(format: "%02d:%02d:%02d,%03d", h, m, sec, milli)
    }

    static func assTime(_ s: Double) -> String {
        let cs = max(0, Int((s * 100).rounded()))
        let h = cs / 360_000
        let m = (cs % 360_000) / 6000
        let sec = (cs % 6000) / 100
        let c = cs % 100
        return String(format: "%d:%02d:%02d.%02d", h, m, sec, c)
    }

    static func parseSRTTime(_ raw: String) -> Double? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        let parts = cleaned.split(separator: ":").map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard !parts.contains(where: { $0 == nil }) else { return nil }
        let values = parts.compactMap { $0 }
        if values.count == 3 { return values[0] * 3600 + values[1] * 60 + values[2] }
        if values.count == 2 { return values[0] * 60 + values[1] }
        return nil
    }

    /// Parse SRT text into timed entries. Tolerates BOM / CRLF / missing index lines.
    static func parseSRT(_ raw: String) -> [CutSubtitleEntry] {
        var text = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        var entries: [CutSubtitleEntry] = []
        let blocks = text.components(separatedBy: "\n\n")
        for block in blocks {
            let lines = block.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
            guard lines.count >= 2 else { continue }
            var timeIdx: Int?
            for (i, line) in lines.prefix(2).enumerated() where line.contains("-->") {
                timeIdx = i
                break
            }
            guard let ti = timeIdx, ti + 1 < lines.count else { continue }
            let parts = lines[ti].components(separatedBy: "-->")
            guard parts.count == 2,
                  let start = parseSRTTime(parts[0]),
                  let end = parseSRTTime(parts[1]) else { continue }
            let body = lines[(ti + 1)...].joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if body.isEmpty { continue }
            entries.append(CutSubtitleEntry(start: start, end: max(end, start + 0.2), text: body))
        }
        return entries.sorted { $0.start < $1.start }
    }

    static func buildSRT(_ entries: [CutSubtitleEntry]) -> String {
        var out: [String] = []
        for (i, e) in entries.enumerated() {
            out.append("\(i + 1)\n\(srtTime(e.start)) --> \(srtTime(e.end))\n\(e.text)\n")
        }
        return out.joined(separator: "\n")
    }

    static func buildASS(entries: [CutSubtitleEntry], size: CutSubtitleSize, width: Int, height: Int) -> String {
        let w = max(2, width), h = max(2, height)
        let fontSize = max(14, Int(Double(h) * size.factor))
        let marginV = max(10, Int(Double(h) * 0.055))
        let outline = max(1.0, Double(h) * 0.0028)
        let shadow = outline * 0.35
        var lines: [String] = []
        lines.append("[Script Info]")
        lines.append("ScriptType: v4.00+")
        lines.append("PlayResX: \(w)")
        lines.append("PlayResY: \(h)")
        lines.append("WrapStyle: 2")
        lines.append("ScaledBorderAndShadow: yes")
        lines.append("")
        lines.append("[V4+ Styles]")
        lines.append("Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding")
        let marginH = max(20, Int(Double(w) * 0.04))
        lines.append("Style: Default,Arial Unicode MS,\(fontSize),&H00FFFFFF,&H000000FF,&H00000000,&H7F000000,-1,0,0,0,100,100,0.5,0,1,\(String(format: "%.1f", outline)),\(String(format: "%.1f", shadow)),2,\(marginH),\(marginH),\(marginV),1")
        lines.append("")
        lines.append("[Events]")
        lines.append("Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text")
        for e in entries {
            let body = e.text
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "{", with: "（")
                .replacingOccurrences(of: "}", with: "）")
                .replacingOccurrences(of: "\n", with: "\\N")
            lines.append("Dialogue: 0,\(assTime(e.start)),\(assTime(e.end)),Default,,0,0,0,,\(body)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func runBurnSubtitle(url: URL, outURL: URL, entries: [CutSubtitleEntry], size: CutSubtitleSize,
                                info: CutMediaInfo, token: CutCancelToken?, onProgress: ((Double) -> Void)? = nil) -> CutRunResult {
        guard info.hasVideo else { return CutRunResult(code: -1, log: "字幕只能烧录到视频里", cancelled: false) }
        guard !entries.isEmpty else { return CutRunResult(code: -1, log: "没有可用的字幕内容", cancelled: false) }
        let ass = buildASS(entries: entries, size: size, width: info.width, height: info.height)
        let assURL = FileManager.default.temporaryDirectory.appendingPathComponent("shouban-sub-\(UUID().uuidString).ass")
        do {
            try ass.write(to: assURL, atomically: true, encoding: .utf8)
        } catch {
            return CutRunResult(code: -1, log: "无法写入字幕样式文件：\(error.localizedDescription)", cancelled: false)
        }
        defer { try? FileManager.default.removeItem(at: assURL) }
        let filter = "ass=\(assURL.path):fontsdir=/System/Library/Fonts/Supplemental"
        let args: [String] = ["-i", url.path, "-map", "0:v:0", "-map", "0:a:0?", "-vf", filter,
                              "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
                              "-c:a", "copy", "-movflags", "+faststart", "-progress", "pipe:1", "-nostats", outURL.path]
        return runFFmpeg(args, total: info.duration, token: token, onProgress: onProgress)
    }

    // MARK: speech to subtitles (on-device Apple Speech)

    static var speechAuthorizationStatus: SFSpeechRecognizerAuthorizationStatus {
        SFSpeechRecognizer.authorizationStatus()
    }

    /// Ask for speech permission (shows the system prompt the first time).
    static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in cont.resume(returning: status) }
        }
    }

    static func speechAvailable(locale: String = "zh-CN") -> (ok: Bool, message: String) {
        guard let r = SFSpeechRecognizer(locale: Locale(identifier: locale)) else {
            return (false, "系统不支持所选语言的语音识别")
        }
        if !r.isAvailable { return (false, "语音识别暂时不可用，请稍后再试") }
        return (true, "")
    }

    /// Recognition languages offered in the UI.
    static var supportedSpeechLanguages: [CutSpeechLanguage] {
        CutSpeechLanguage.allCases.filter { speechAvailable(locale: $0.locale).ok }
    }

    // MARK: - Whisper 本地语音转文字模型（mlx_whisper + mlx-community/whisper-large-v3-turbo）

    static let whisperRepo = "mlx-community/whisper-large-v3-turbo"
    static let whisperModelSizeMB = 1600

    /// 默认用用户主目录；测试安装流程时可用环境变量 SHOUBIAN_HOME 指向临时目录。
    static var whisperHome: String {
        ProcessInfo.processInfo.environment["SHOUBIAN_HOME"] ?? NSHomeDirectory()
    }

    /// mlx_whisper 命令行（用户目录里的 ~/.whisper_venv 或 Homebrew 安装）。
    static var whisperCLI: String? {
        let home = whisperHome
        let candidates = [
            home + "/.whisper_venv/bin/mlx_whisper",
            "/opt/homebrew/bin/mlx_whisper",
            "/usr/local/bin/mlx_whisper"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// 已下载到本机的 Whisper 模型快照目录（含完整体重文件）。
    static var whisperModelDir: String? {
        let hub = whisperHome + "/.cache/huggingface/hub/models--" + whisperRepo.replacingOccurrences(of: "/", with: "--") + "/snapshots"
        guard let dirs = try? FileManager.default.contentsOfDirectory(atPath: hub) else { return nil }
        for d in dirs {
            let p = hub + "/" + d
            for name in ["weights.safetensors", "model.safetensors"] {
                let weights = p + "/" + name
                // 模型文件是 HF 缓存里的符号链接，必须先解析再取大小（attributesOfItem 不跟随链接）
                let resolved = URL(fileURLWithPath: weights).resolvingSymlinksInPath().path
                if let attrs = try? FileManager.default.attributesOfItem(atPath: resolved),
                   let size = (attrs[.size] as? NSNumber)?.int64Value, size > 200_000_000 {
                    return p
                }
            }
        }
        return nil
    }

    /// 本机 Whisper 模型是否就绪（命令行 + 模型都在）。
    static var whisperReady: Bool { whisperCLI != nil && whisperModelDir != nil }

    private static func findExecutable(_ candidates: [String]) -> String? {
        candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static var whisperUVPath: String? {
        findExecutable([NSHomeDirectory() + "/.local/bin/uv", "/opt/homebrew/bin/uv", "/usr/local/bin/uv"])
    }

    static var whisperPythonPath: String? {
        findExecutable(["/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"])
    }

    static var whisperInstallerAvailable: Bool { whisperUVPath != nil || whisperPythonPath != nil }

    private static func runStreaming(_ exe: String, _ args: [String], env extra: [String: String] = [:], job: SpeechJob?, onLog: @escaping (String) -> Void) async -> (code: Int32, output: String) {
        await withCheckedContinuation { (cont: CheckedContinuation<(code: Int32, output: String), Never>) in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: exe)
            p.arguments = args
            var env = ProcessInfo.processInfo.environment
            env["PYTHONIOENCODING"] = "utf-8"
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:" + (env["PATH"] ?? "")
            for (k, v) in extra { env[k] = v }
            p.environment = env
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = pipe
            var collected = ""
            let lock = NSLock()
            do {
                try p.run()
                job?.setProcess(p)
                let h = pipe.fileHandleForReading
                while true {
                    let d = h.availableData
                    if d.isEmpty { break }
                    let text = String(decoding: d, as: UTF8.self).replacingOccurrences(of: "\r", with: "\n")
                    lock.lock(); collected += text; lock.unlock()
                    for raw in text.split(separator: "\n") {
                        let line = String(raw).trimmingCharacters(in: .whitespaces)
                        if !line.isEmpty { onLog(line) }
                    }
                }
                p.waitUntilExit()
                job?.setProcess(nil)
                lock.lock(); let out = collected; lock.unlock()
                cont.resume(returning: (p.terminationStatus, out))
            } catch {
                job?.setProcess(nil)
                cont.resume(returning: (-1, "无法启动 \(exe)：\(error.localizedDescription)"))
            }
        }
    }

    /// 一键安装本机 Whisper 环境：uv（或 python3）建 ~/.whisper_venv → 装 mlx-whisper → 下载 whisper-large-v3-turbo 模型（优先 hf-mirror）。
    static func installWhisper(job: SpeechJob?, onLog: @escaping (String) -> Void) async -> Result<Void, CutMessageError> {
        #if !arch(arm64)
        return .failure(CutMessageError(message: "Whisper 本机模型需要 Apple Silicon（M 系列）芯片；这台 Mac 会继续使用 Apple 语音识别"))
        #else
        if whisperReady { return .success(()) }
        let home = whisperHome
        let venv = home + "/.whisper_venv"
        let python = venv + "/bin/python"
        if whisperCLI == nil {
            guard whisperInstallerAvailable else {
                return .failure(CutMessageError(message: "没找到 python3 或 uv，无法安装 Whisper 环境。请先在终端执行 xcode-select --install（或从 python.org 安装 Python 3.11+）后重试；不安装也能用 Apple 语音识别。"))
            }
            if !FileManager.default.isExecutableFile(atPath: python) {
                if let uv = whisperUVPath {
                    onLog("==> 用 uv 创建 Python 环境 \(venv)")
                    var r = await runStreaming(uv, ["venv", venv, "--python", "3.11"], job: job, onLog: onLog)
                    if r.code != 0 {
                        onLog("uv --python 3.11 失败（退出码 \(r.code)），改用系统 python3")
                        let py = whisperPythonPath ?? "/usr/bin/python3"
                        r = await runStreaming(py, ["-m", "venv", venv], job: job, onLog: onLog)
                        if r.code != 0 {
                            return .failure(CutMessageError(message: "创建 Python 环境失败：\(r.output.split(separator: "\n").suffix(2).joined(separator: " "))"))
                        }
                    }
                } else {
                    let py = whisperPythonPath ?? "/usr/bin/python3"
                    onLog("==> 用系统 python3 创建环境 \(venv)")
                    let r = await runStreaming(py, ["-m", "venv", venv], job: job, onLog: onLog)
                    if r.code != 0 {
                        return .failure(CutMessageError(message: "创建 Python 环境失败：\(r.output.split(separator: "\n").suffix(2).joined(separator: " "))"))
                    }
                }
            }
            guard FileManager.default.isExecutableFile(atPath: python) else {
                return .failure(CutMessageError(message: "Python 环境没建成功（缺少 \(python)）"))
            }
            onLog("==> 安装 mlx-whisper（联网，可能需要几分钟）")
            var installCode: Int32 = -1
            var lastOut = ""
            if let uv = whisperUVPath {
                let r = await runStreaming(uv, ["pip", "install", "--python", python, "mlx-whisper"], job: job, onLog: onLog)
                installCode = r.code; lastOut = r.output
            }
            if whisperCLI == nil {
                // uv 不可用或失败时，用 venv 里的 pip 再试一次
                onLog("==> 用 venv pip 安装 mlx-whisper")
                let pip = venv + "/bin/pip"
                var r = await runStreaming(pip, ["install", "--upgrade", "pip"], job: job, onLog: onLog)
                r = await runStreaming(pip, ["install", "mlx-whisper"], job: job, onLog: onLog)
                installCode = r.code; lastOut = r.output
            }
            if job?.cancelled == true { return .failure(CutMessageError(message: "已停止")) }
            guard whisperCLI != nil else {
                return .failure(CutMessageError(message: "安装 mlx-whisper 失败（退出码 \(installCode)）：\(lastOut.split(separator: "\n").suffix(2).joined(separator: " "))"))
            }
        }
        if whisperModelDir == nil {
            onLog("==> 下载 Whisper 模型 \(whisperRepo)（约 1.6 GB，需联网）")
            let snippet = "from huggingface_hub import snapshot_download; print('MODEL_PATH=' + snapshot_download('\(whisperRepo)'))"
            var ok = false
            for endpoint in ["https://hf-mirror.com", ""] {
                if job?.cancelled == true { return .failure(CutMessageError(message: "已停止")) }
                var extra: [String: String] = ["HF_HOME": home + "/.cache/huggingface"]
                if !endpoint.isEmpty { extra["HF_ENDPOINT"] = endpoint }
                onLog(endpoint.isEmpty ? "==> 尝试官方 huggingface.co" : "==> 模型源：\(endpoint)")
                let r = await runStreaming(python, ["-c", snippet], env: extra, job: job, onLog: onLog)
                if r.code == 0 && whisperModelDir != nil { ok = true; break }
                onLog("下载失败（退出码 \(r.code)）：\(r.output.split(separator: "\n").suffix(2).joined(separator: " "))")
            }
            if job?.cancelled == true { return .failure(CutMessageError(message: "已停止")) }
            guard ok, whisperReady else {
                return .failure(CutMessageError(message: "Whisper 模型下载失败，请检查网络后重试；不下载也能用 Apple 语音识别。"))
            }
        }
        onLog("==> Whisper 环境已就绪")
        return whisperReady ? .success(()) : .failure(CutMessageError(message: "安装完但检测不到 Whisper，请重启手边再试"))
        #endif
    }

    static func whisperStatusText() -> String {
        if whisperModelDir != nil {
            let repo = String(whisperRepo.split(separator: "/").last ?? "")
            return LF("Whisper 本机模型（%@）已就绪", repo)
        }
        if whisperCLI != nil { return L("已装 mlx_whisper，但还没下载 Whisper 模型（约 1.6 GB）") }
        return L("未安装 Whisper 模型，改用 Apple 语音识别")
    }

    private static func runWhisperProcess(_ executable: String, _ args: [String], job: SpeechJob) async -> (code: Int32, err: String) {
        await withCheckedContinuation { (cont: CheckedContinuation<(code: Int32, err: String), Never>) in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: executable)
            p.arguments = args
            var env = ProcessInfo.processInfo.environment
            env["PYTHONIOENCODING"] = "utf-8"
            env["HF_HUB_OFFLINE"] = "1"
            // 从 Finder / 程序坞启动时 PATH 通常只有 /usr/bin:/bin:/usr/sbin:/sbin，
            // mlx_whisper 内部还会再调用 ffmpeg（subprocess），所以必须补上 Homebrew 等目录。
            var pathParts = (env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin").split(separator: ":").map(String.init)
            var extraDirs: [String] = []
            if let ff = ffmpegPath { extraDirs.append((ff as NSString).deletingLastPathComponent) }
            extraDirs += ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
            for d in extraDirs.reversed() where !d.isEmpty && !pathParts.contains(d) {
                pathParts.insert(d, at: 0)
            }
            env["PATH"] = pathParts.joined(separator: ":")
            p.environment = env
            let errPipe = Pipe()
            p.standardError = errPipe
            p.standardOutput = FileHandle.nullDevice
            do {
                try p.run()
                job.setProcess(p)
                p.waitUntilExit()
                let data = errPipe.fileHandleForReading.readDataToEndOfFile()
                job.setProcess(nil)
                let text = String(data: data, encoding: .utf8) ?? ""
                cont.resume(returning: (p.terminationStatus, String(text.suffix(1200))))
            } catch {
                job.setProcess(nil)
                cont.resume(returning: (-1, error.localizedDescription))
            }
        }
    }

    private static let whisperLogQueue = DispatchQueue(label: "shoubian.whisper.log")

    static func whisperLog(_ line: String) {
        whisperLogQueue.async {
            let dir = NSHomeDirectory() + "/Library/Logs"
            let path = dir + "/Shoubian-whisper.log"
            let fmt = DateFormatter()
            fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
            let entry = "[\(fmt.string(from: Date()))] \(line)\n"
            if let handle = FileHandle(forWritingAtPath: path) {
                handle.seekToEndOfFile()
                handle.write(entry.data(using: .utf8)!)
                handle.closeFile()
            } else {
                try? entry.write(toFile: path, atomically: true, encoding: .utf8)
            }
        }
    }

    /// 用 Whisper 模型识别：每 5 分钟切一段（16 kHz 单声道 wav）逐段转写，合并成 SRT 条目。
    private static func transcribeWhisper(url: URL, duration: Double, language: CutSpeechLanguage, job: SpeechJob, onProgress: @escaping (Double) -> Void) async -> Result<[CutSubtitleEntry], CutMessageError> {
        guard let cli = whisperCLI, let model = whisperModelDir else {
            return .failure(CutMessageError(message: "Whisper 模型还没准备好：需要 ~/.whisper_venv/bin/mlx_whisper 和 whisper-large-v3-turbo 模型"))
        }
        guard let ff = ffmpegPath else { return .failure(CutMessageError(message: "找不到 ffmpeg")) }
        let total = max(duration, 1.0)
        let chunkLen = 300.0
        let chunkCount = max(1, Int(ceil(total / chunkLen)))
        var entries: [CutSubtitleEntry] = []
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("shouban-whisper-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let code = language.whisperCode
        var cutFailed = 0
        var procFailed = 0
        var emptySRT = 0
        var lastError = ""
        whisperLog("START url=\(url.path) duration=\(String(format: "%.1f", total)) lang=\(language.rawValue)/\(code) chunks=\(chunkCount) cli=\(cli) model=\(model)")
        for i in 0..<chunkCount {
            if job.cancelled { return .failure(CutMessageError(message: "已停止")) }
            let start = Double(i) * chunkLen
            let len = min(chunkLen, total - start)
            if len < 0.3 { break }
            let wav = tmpDir.appendingPathComponent("chunk-\(i).wav")
            let cut = runTool(ff, ["-v", "error", "-nostdin", "-y", "-ss", fmt2(start), "-t", fmt2(len),
                                   "-i", url.path, "-vn", "-ac", "1", "-ar", "16000", "-c:a", "pcm_s16le", wav.path], timeout: 120)
            if cut.code != 0 || !FileManager.default.fileExists(atPath: wav.path) {
                cutFailed += 1
                lastError = "ffmpeg 切音频失败(code=\(cut.code)) \(cut.err.suffix(200))"
                whisperLog("chunk \(i) CUT FAIL code=\(cut.code) err=\(cut.err.suffix(300))")
                continue
            }
            let name = "part-\(i)"
            let r = await runWhisperProcess(cli, [wav.path, "--model", model, "--language", code, "--task", "transcribe",
                                                   "--output-format", "srt", "--output-dir", tmpDir.path, "--output-name", name], job: job)
            if job.cancelled { return .failure(CutMessageError(message: "已停止")) }
            let srtURL = tmpDir.appendingPathComponent("\(name).srt")
            let exists = FileManager.default.fileExists(atPath: srtURL.path)
            var chunkEntries = 0
            if let text = try? String(contentsOf: srtURL, encoding: .utf8) {
                let parsed = parseSRT(text)
                for e in parsed {
                    entries.append(CutSubtitleEntry(start: e.start + start, end: e.end + start, text: e.text))
                }
                chunkEntries = parsed.count
                try? FileManager.default.removeItem(at: srtURL)
            }
            if chunkEntries == 0 { emptySRT += 1 }
            if r.code != 0 {
                procFailed += 1
                lastError = "Whisper 退出码 \(r.code)：\(r.err.suffix(200))"
            }
            whisperLog("chunk \(i) start=\(Int(start)) whisperCode=\(r.code) srt=\(exists) entries=\(chunkEntries) err=\(r.err.suffix(250))")
            if r.code != 0 && entries.isEmpty && procFailed == i + 1 {
                return .failure(CutMessageError(message: "Whisper 识别失败：\(r.err.split(separator: "\n").suffix(2).joined(separator: " "))"))
            }
            onProgress(Double(i + 1) / Double(chunkCount))
        }
        if job.cancelled { return .failure(CutMessageError(message: "已停止")) }
        if entries.isEmpty {
            whisperLog("EMPTY chunks=\(chunkCount) cutFailed=\(cutFailed) procFailed=\(procFailed) emptySRT=\(emptySRT) lastError=\(lastError)")
            let detail = "（\(chunkCount) 段：无音轨/切音频失败 \(cutFailed) 段，Whisper 出错 \(procFailed) 段，空字幕 \(emptySRT) 段）"
            return .failure(CutMessageError(message: "Whisper 没有识别到语音内容：视频可能没有音轨、人声太小，或「识别语言」和说话语言不一致 \(detail)\(lastError.isEmpty ? "" : "；最后错误：\(lastError)")"))
        }
        var fixed: [CutSubtitleEntry] = []
        for var e in entries {
            e.start = max(0, e.start)
            if let prev = fixed.last, e.start < prev.end { e.start = prev.end + 0.02 }
            if duration > 0 { e.end = min(e.end, duration) }
            if e.end <= e.start { e.end = e.start + 0.4 }
            fixed.append(e)
        }
        return .success(fixed)
    }

    /// 会议纪要：用 Whisper 转写任意音频/视频文件；languageCode 传 nil 或 "auto" 时自动检测语言。
    static func transcribeAudio(url: URL, languageCode: String?, job: SpeechJob, onProgress: @escaping (Double) -> Void) async -> Result<[CutSubtitleEntry], CutMessageError> {
        guard let cli = whisperCLI, let model = whisperModelDir else {
            return .failure(CutMessageError(message: L("Whisper 模型还没准备好：需要 ~/.whisper_venv/bin/mlx_whisper 和 whisper-large-v3-turbo 模型")))
        }
        guard let ff = ffmpegPath else { return .failure(CutMessageError(message: L("找不到 ffmpeg"))) }
        guard let info = probe(url) else {
            return .failure(CutMessageError(message: L("读不出音频文件信息（格式不支持或文件已损坏）")))
        }
        guard info.hasAudio else {
            return .failure(CutMessageError(message: L("这个文件里没有声音")))
        }
        let total = max(info.duration, 0)
        let chunkLen = 300.0
        let chunkCount = total > 0 ? max(1, Int(ceil(total / chunkLen))) : 1
        var entries: [CutSubtitleEntry] = []
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("shouban-meeting-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let code = (languageCode == nil || languageCode == "auto") ? nil : languageCode
        var cutFailed = 0
        var procFailed = 0
        var emptySRT = 0
        var lastError = ""
        whisperLog("MEETING START url=\(url.path) duration=\(String(format: "%.1f", total)) lang=\(code ?? "auto") chunks=\(chunkCount)")
        for i in 0..<chunkCount {
            if job.cancelled { return .failure(CutMessageError(message: "已停止")) }
            let start = Double(i) * chunkLen
            let len = total > 0 ? min(chunkLen, total - start) : 0
            if total > 0 && len < 0.3 { break }
            let wav = tmpDir.appendingPathComponent("chunk-\(i).wav")
            var cutArgs = ["-v", "error", "-nostdin", "-y"]
            if total > 0 { cutArgs += ["-ss", fmt2(start), "-t", fmt2(len)] }
            cutArgs += ["-i", url.path, "-vn", "-ac", "1", "-ar", "16000", "-c:a", "pcm_s16le", wav.path]
            let cut = runTool(ff, cutArgs, timeout: 300)
            if cut.code != 0 || !FileManager.default.fileExists(atPath: wav.path) {
                cutFailed += 1
                lastError = "ffmpeg 切音频失败(code=\(cut.code)) \(cut.err.suffix(200))"
                whisperLog("MEETING chunk \(i) CUT FAIL code=\(cut.code) err=\(cut.err.suffix(300))")
                continue
            }
            let name = "part-\(i)"
            var whArgs = [wav.path, "--model", model]
            if let code, !code.isEmpty {
                whArgs += ["--language", code]
            }
            whArgs += ["--task", "transcribe", "--output-format", "srt", "--output-dir", tmpDir.path, "--output-name", name]
            let r = await runWhisperProcess(cli, whArgs, job: job)
            if job.cancelled { return .failure(CutMessageError(message: "已停止")) }
            let srtURL = tmpDir.appendingPathComponent("\(name).srt")
            let exists = FileManager.default.fileExists(atPath: srtURL.path)
            var chunkEntries = 0
            if let text = try? String(contentsOf: srtURL, encoding: .utf8) {
                let parsed = parseSRT(text)
                for e in parsed {
                    entries.append(CutSubtitleEntry(start: e.start + start, end: e.end + start, text: e.text))
                }
                chunkEntries = parsed.count
                try? FileManager.default.removeItem(at: srtURL)
            }
            if chunkEntries == 0 { emptySRT += 1 }
            if r.code != 0 {
                procFailed += 1
                lastError = "Whisper 退出码 \(r.code)：\(r.err.suffix(200))"
            }
            whisperLog("MEETING chunk \(i) start=\(Int(start)) whisperCode=\(r.code) srt=\(exists) entries=\(chunkEntries) err=\(r.err.suffix(250))")
            if r.code != 0 && entries.isEmpty && procFailed == i + 1 {
                return .failure(CutMessageError(message: "Whisper 识别失败：\(r.err.split(separator: "\n").suffix(2).joined(separator: " "))"))
            }
            onProgress(Double(i + 1) / Double(chunkCount))
        }
        if job.cancelled { return .failure(CutMessageError(message: "已停止")) }
        if entries.isEmpty {
            whisperLog("MEETING EMPTY chunks=\(chunkCount) cutFailed=\(cutFailed) procFailed=\(procFailed) emptySRT=\(emptySRT) lastError=\(lastError)")
            let detail = "（\(chunkCount) 段：无音轨/切音频失败 \(cutFailed) 段，Whisper 出错 \(procFailed) 段，空字幕 \(emptySRT) 段）"
            return .failure(CutMessageError(message: "Whisper 没有识别到语音内容：录音可能没有人声，或「识别语言」和说话语言不一致 \(detail)\(lastError.isEmpty ? "" : "；最后错误：\(lastError)")"))
        }
        var fixed: [CutSubtitleEntry] = []
        for var e in entries {
            e.start = max(0, e.start)
            if let prev = fixed.last, e.start < prev.end { e.start = prev.end + 0.02 }
            if total > 0 { e.end = min(e.end, total) }
            if e.end <= e.start { e.end = e.start + 0.4 }
            fixed.append(e)
        }
        return .success(fixed)
    }

    /// 会议纪要实时转写：直接识别已经切好的 16 kHz 单声道 wav（不再经过 ffmpeg 切段）。
    static func transcribeWav(url: URL, languageCode: String?, job: SpeechJob) async -> Result<[CutSubtitleEntry], CutMessageError> {
        guard let cli = whisperCLI, let model = whisperModelDir else {
            return .failure(CutMessageError(message: L("Whisper 模型还没准备好：需要 ~/.whisper_venv/bin/mlx_whisper 和 whisper-large-v3-turbo 模型")))
        }
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("shouban-live-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        var args = [url.path, "--model", model]
        if let code = languageCode, !code.isEmpty, code != "auto" {
            args += ["--language", code]
        }
        args += ["--task", "transcribe", "--output-format", "srt", "--output-dir", tmpDir.path, "--output-name", "chunk"]
        let r = await runWhisperProcess(cli, args, job: job)
        if job.cancelled { return .failure(CutMessageError(message: "已停止")) }
        let srt = tmpDir.appendingPathComponent("chunk.srt")
        if let text = try? String(contentsOf: srt, encoding: .utf8) {
            return .success(parseSRT(text))
        }
        if r.code != 0 {
            let msg = r.err.split(separator: "\n").suffix(2).joined(separator: " ")
            return .failure(CutMessageError(message: "Whisper 识别失败：\(msg)"))
        }
        return .success([])
    }

    static func transcribe(url: URL, duration: Double, locale: String, job: SpeechJob, onProgress: @escaping (Double) -> Void) async -> Result<[CutSubtitleEntry], CutMessageError> {
        if whisperReady, let lang = CutSpeechLanguage.allCases.first(where: { $0.locale == locale }) {
            return await transcribeWhisper(url: url, duration: duration, language: lang, job: job, onProgress: onProgress)
        }
        return await transcribeApple(url: url, duration: duration, locale: locale, job: job, onProgress: onProgress)
    }

    static func transcribeApple(url: URL, duration: Double, locale: String, job: SpeechJob, onProgress: @escaping (Double) -> Void) async -> Result<[CutSubtitleEntry], CutMessageError> {
        var status = SFSpeechRecognizer.authorizationStatus()
        if status == .notDetermined {
            status = await requestSpeechAuthorization()
        }
        guard status == .authorized else {
            return .failure(CutMessageError(message: "未获得语音识别权限：请到 系统设置 → 隐私与安全性 → 语音识别 里允许「手边」后重试。"))
        }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale)) else {
            return .failure(CutMessageError(message: "系统不支持所选语言的语音识别"))
        }
        guard recognizer.isAvailable else { return .failure(CutMessageError(message: "语音识别暂时不可用，请稍后再试")) }
        guard ffmpegPath != nil else { return .failure(CutMessageError(message: "找不到 ffmpeg")) }
        let total = max(duration, 1.0)
        let chunkLen = 40.0
        let chunkCount = max(1, Int(ceil(total / chunkLen)))
        var entries: [CutSubtitleEntry] = []
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("shouban-asr-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        for i in 0..<chunkCount {
            if job.cancelled { return .failure(CutMessageError(message: "已停止")) }
            let start = Double(i) * chunkLen
            let len = min(chunkLen, total - start)
            if len < 0.3 { break }
            let wav = tmpDir.appendingPathComponent("chunk-\(i).wav")
            let r = runTool(ffmpegPath!, ["-v", "error", "-nostdin", "-ss", fmt2(start), "-t", fmt2(len),
                                          "-i", url.path, "-vn", "-ac", "1", "-ar", "16000", "-c:a", "pcm_s16le", wav.path], timeout: 120)
            if r.code != 0 || !FileManager.default.fileExists(atPath: wav.path) { continue }
            let res = await recognizeChunk(wav, recognizer: recognizer, job: job, onDevice: recognizer.supportsOnDeviceRecognition)
            if job.cancelled { return .failure(CutMessageError(message: "已停止")) }
            if let err = res.error {
                // 某一段没人说话（片头音乐、空镜、停顿）时 Apple 会报 "No speech detected"，
                // 直接跳过继续下一段；否则整条视频会被第一段静音误判为失败。
                let low = err.lowercased()
                let silentChunk = low.contains("no speech")
                if i == 0 && !silentChunk { return .failure(CutMessageError(message: speechErrorText(err))) }
                continue
            }
            for e in res.entries {
                entries.append(CutSubtitleEntry(start: e.start + start, end: e.end + start, text: e.text))
            }
            onProgress(Double(i + 1) / Double(chunkCount))
        }
        if job.cancelled { return .failure(CutMessageError(message: "已停止")) }
        if entries.isEmpty { return .failure(CutMessageError(message: "没有识别到语音内容：视频可能没有音轨、人声太小，或「识别语言」和说话语言不一致")) }
        var fixed: [CutSubtitleEntry] = []
        for var e in entries {
            e.start = max(0, e.start)
            if let prev = fixed.last, e.start < prev.end { e.start = prev.end + 0.02 }
            if duration > 0 { e.end = min(e.end, duration) }
            if e.end <= e.start { e.end = e.start + 0.4 }
            fixed.append(e)
        }
        return .success(fixed)
    }

    private static func speechErrorText(_ raw: String) -> String {
        let low = raw.lowercased()
        if low.contains("no speech") || low.contains("no speech detected") {
            return "识别失败：没有识别到人声。请确认这个视频有声音、人声清楚，且「识别语言」和说话语言一致；纯音乐、音效、太小声或静音的视频识别不出来"
        }
        if raw == "识别超时" {
            return "识别失败：Apple 语音识别超时没有返回，请再试一次或换一段较短的视频"
        }
        if low.contains("network") || low.contains("internet") || low.contains("connection") || low.contains("offline") {
            return "识别失败：当前语言（日本語 / 한국어）走 Apple 在线识别，需要联网；请检查网络后重试"
        }
        if low.contains("kafassistanterror") || low.contains("siri") || low.contains("dictation") || low.contains("assistant") {
            return "识别失败：本机离线听写资源不可用。可到 系统设置 → 键盘 → 听写 打开该语言，或改用中文 / English 识别（\(raw)）"
        }
        return "识别失败：\(raw)"
    }

    private static func recognizeChunk(_ wav: URL, recognizer: SFSpeechRecognizer, job: SpeechJob, onDevice: Bool) async -> (entries: [CutSubtitleEntry], error: String?) {
        await withCheckedContinuation { (cont: CheckedContinuation<(entries: [CutSubtitleEntry], error: String?), Never>) in
            let lock = NSLock()
            var done = false
            func finish(_ value: (entries: [CutSubtitleEntry], error: String?)) {
                lock.lock()
                if done { lock.unlock(); return }
                done = true
                lock.unlock()
                cont.resume(returning: value)
            }
            let req = SFSpeechURLRecognitionRequest(url: wav)
            // 中文 / English 有离线听写资源时强制离线；日本語 / 한국어 没有时交给 Apple 的服务器识别（需要联网）。
            req.requiresOnDeviceRecognition = onDevice
            req.shouldReportPartialResults = false
            req.taskHint = .dictation
            let task = recognizer.recognitionTask(with: req) { result, error in
                if let result, result.isFinal {
                    finish((entriesFromSpeech(result), nil))
                } else if let error {
                    finish(([], error.localizedDescription))
                }
            }
            job.setTask(task)
            DispatchQueue.global().asyncAfter(deadline: .now() + 95) {
                finish(([], "识别超时"))
            }
        }
    }

    private static func entriesFromSpeech(_ result: SFSpeechRecognitionResult) -> [CutSubtitleEntry] {
        var out: [CutSubtitleEntry] = []
        for seg in result.bestTranscription.segments {
            let s = seg.substring.trimmingCharacters(in: .whitespacesAndNewlines)
            if s.isEmpty { continue }
            let start = max(0, seg.timestamp)
            let end = max(start + 0.25, seg.timestamp + seg.duration)
            if let last = out.last, start - last.end <= 0.9, (last.text.count + s.count) <= 18, end - last.start <= 6.0 {
                var merged = last
                if needsSpace(last.text.last, s.first) { merged.text += " " }
                merged.text += s
                merged.end = max(last.end, end)
                out[out.count - 1] = merged
            } else {
                out.append(CutSubtitleEntry(start: start, end: end, text: s))
            }
        }
        return out
    }

    private static func needsSpace(_ a: Character?, _ b: Character?) -> Bool {
        guard let a, let b else { return false }
        return a.isASCII && b.isASCII && (a.isLetter || a.isNumber) && (b.isLetter || b.isNumber)
    }

    // MARK: watermark

    private static func ensureWatermarkFont() -> String? {
        let target = FileManager.default.temporaryDirectory.appendingPathComponent("shouban-wm-font.ttf").path
        if FileManager.default.fileExists(atPath: target) { return target }
        let candidates = ["/System/Library/Fonts/Supplemental/Arial Unicode.ttf", "/Library/Fonts/Arial Unicode.ttf"]
        for c in candidates where FileManager.default.fileExists(atPath: c) {
            try? FileManager.default.createSymbolicLink(atPath: target, withDestinationPath: c)
            if FileManager.default.fileExists(atPath: target) { return target }
            try? FileManager.default.copyItem(atPath: c, toPath: target)
            if FileManager.default.fileExists(atPath: target) { return target }
        }
        return nil
    }

    static func runWatermark(url: URL, outURL: URL, config: CutWatermarkConfig, info: CutMediaInfo,
                             token: CutCancelToken?, onProgress: ((Double) -> Void)? = nil) -> CutRunResult {
        guard info.hasVideo else { return CutRunResult(code: -1, log: "水印只能加到视频上", cancelled: false) }
        let w = max(2, info.width), h = max(2, info.height)
        let margin = Int(Double(min(w, h)) * 0.03)
        var args: [String] = ["-i", url.path]
        var baseArgs: [String] = ["-map", "0:a:0?"]
        var cleanup: [URL] = []
        defer { for u in cleanup { try? FileManager.default.removeItem(at: u) } }
        switch config.kind {
        case .text:
            let text = config.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return CutRunResult(code: -1, log: "水印文字不能为空", cancelled: false) }
            guard let font = ensureWatermarkFont() else {
                return CutRunResult(code: -1, log: "找不到可用字体（Arial Unicode）", cancelled: false)
            }
            let textURL = FileManager.default.temporaryDirectory.appendingPathComponent("shouban-wm-\(UUID().uuidString).txt")
            do {
                try text.write(to: textURL, atomically: true, encoding: .utf8)
            } catch {
                return CutRunResult(code: -1, log: "无法写入水印文字：\(error.localizedDescription)", cancelled: false)
            }
            cleanup.append(textURL)
            let fontSize = max(12, Int(Double(h) * config.size.factor))
            let border = max(1, Int((Double(fontSize) * 0.055).rounded()))
            let opacity = fmt2(min(1, max(0.05, config.opacity)))
            let color = config.lightText ? "white@\(opacity)" : "black@\(opacity)"
            let borderColor = config.lightText ? "black@0.45" : "white@0.55"
            let pos: String
            switch config.position {
            case .topLeft: pos = "x=\(margin):y=\(margin)"
            case .topRight: pos = "x=w-tw-\(margin):y=\(margin)"
            case .center: pos = "x=(w-tw)/2:y=(h-th)/2"
            case .bottomLeft: pos = "x=\(margin):y=h-th-\(margin)"
            case .bottomRight: pos = "x=w-tw-\(margin):y=h-th-\(margin)"
            }
            let filter = "drawtext=fontfile=\(font):textfile=\(textURL.path):expansion=none:fontsize=\(fontSize):fontcolor=\(color):borderw=\(border):bordercolor=\(borderColor):\(pos)"
            args += ["-map", "0:v:0"]
            args += baseArgs
            args += ["-vf", filter, "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p", "-c:a", "copy"]
        case .image:
            guard let img = config.imageURL, FileManager.default.fileExists(atPath: img.path) else {
                return CutRunResult(code: -1, log: "请先选择水印图片", cancelled: false)
            }
            let targetW = max(16, Int(Double(w) * min(0.8, max(0.05, config.imageScale))))
            let opacity = fmt2(min(1, max(0.05, config.opacity)))
            args += ["-i", img.path]
            let pos: String
            switch config.position {
            case .topLeft: pos = "\(margin):\(margin)"
            case .topRight: pos = "W-w-\(margin):\(margin)"
            case .center: pos = "(W-w)/2:(H-h)/2"
            case .bottomLeft: pos = "\(margin):H-h-\(margin)"
            case .bottomRight: pos = "W-w-\(margin):H-h-\(margin)"
            }
            let filter = "[1:v]scale=\(targetW):-2,format=rgba,colorchannelmixer=aa=\(opacity)[wm];[0:v][wm]overlay=\(pos)[v]"
            args += ["-filter_complex", filter, "-map", "[v]", "-map", "0:a:0?",
                     "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p", "-c:a", "copy"]
        }
        args += ["-movflags", "+faststart", "-progress", "pipe:1", "-nostats", outURL.path]
        return runFFmpeg(args, total: info.duration, token: token, onProgress: onProgress)
    }

    /// Render a small transparent PNG logo used by `--cut-sample-image` UI checks.
    static func makeSampleWatermarkImage() -> URL? {
        let side: CGFloat = 240
        let img = NSImage(size: NSSize(width: side, height: side))
        img.lockFocus()
        NSColor.clear.setFill()
        NSRect(x: 0, y: 0, width: side, height: side).fill()
        let path = NSBezierPath(roundedRect: NSRect(x: 12, y: 12, width: side - 24, height: side - 24), xRadius: 44, yRadius: 44)
        NSColor(calibratedRed: 0.05, green: 0.40, blue: 0.92, alpha: 0.95).setFill()
        path.fill()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 66, weight: .bold),
            .foregroundColor: NSColor.white
        ]
        let str = NSAttributedString(string: "手边", attributes: attrs)
        let sz = str.size()
        str.draw(at: NSPoint(x: (side - sz.width) / 2, y: (side - sz.height) / 2))
        img.unlockFocus()
        guard let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("shouban-wm-sample.png")
        do {
            try png.write(to: url)
            return url
        } catch {
            return nil
        }
    }

    // MARK: translation (subtitle text, multilingual)

    static func guessSourceCode(_ text: String) -> String {
        let scalars = text.unicodeScalars
        if scalars.contains(where: { (0xAC00...0xD7AF).contains($0.value) || (0x1100...0x11FF).contains($0.value) }) { return "ko" }
        if scalars.contains(where: { (0x3040...0x30FF).contains($0.value) }) { return "ja" }
        if scalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) }) { return "zh-CN" }
        return "en"
    }

    /// Extract the translated text from a Google `translate_a/single` response.
    static func parseGoogleTranslateText(_ data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [Any],
              let segs = obj.first as? [Any] else { return nil }
        var out = ""
        for s in segs {
            if let arr = s as? [Any], let first = arr.first as? String {
                out += first
            }
        }
        return out.isEmpty ? nil : out
    }

    private static func applySystemProxy(_ config: URLSessionConfiguration) {
        guard let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any] else { return }
        let host = (settings[kCFNetworkProxiesHTTPSProxy as String] as? String)
            ?? (settings[kCFNetworkProxiesHTTPProxy as String] as? String) ?? ""
        let httpsPort = (settings[kCFNetworkProxiesHTTPSPort as String] as? NSNumber)?.intValue ?? 0
        let httpPort = (settings[kCFNetworkProxiesHTTPPort as String] as? NSNumber)?.intValue ?? 0
        let port = httpsPort > 0 ? httpsPort : httpPort
        let enabled = ((settings[kCFNetworkProxiesHTTPSEnable as String] as? NSNumber)?.boolValue ?? false)
            || ((settings[kCFNetworkProxiesHTTPEnable as String] as? NSNumber)?.boolValue ?? false)
        tlog("proxy host=\(host) port=\(port) enabled=\(enabled)")
        if enabled, !host.isEmpty, port > 0 {
            config.connectionProxyDictionary = [
                kCFNetworkProxiesHTTPEnable as String: 1,
                kCFNetworkProxiesHTTPProxy as String: host,
                kCFNetworkProxiesHTTPPort as String: port,
                kCFNetworkProxiesHTTPSEnable as String: 1,
                kCFNetworkProxiesHTTPSProxy as String: host,
                kCFNetworkProxiesHTTPSPort as String: port
            ]
        }
    }

    private static func httpGetData(url: URL, direct: Bool, timeout: TimeInterval = 20) async -> (data: Data?, status: Int) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 10
        if direct {
            config.connectionProxyDictionary = [:]
        } else {
            applySystemProxy(config)
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = timeout
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        do {
            let (data, resp) = try await URLSession(configuration: config).data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if !(200...299).contains(code) {
                tlog("http status=\(code) direct=\(direct) url=\(url.host ?? "") body=\(String(data: data.prefix(80), encoding: .utf8) ?? "")")
                return (nil, code)
            }
            return (data, code)
        } catch {
            tlog("http error direct=\(direct) url=\(url.host ?? "") err=\(error.localizedDescription)")
            return (nil, 0)
        }
    }

    private static func tlog(_ s: String) {
        if ProcessInfo.processInfo.environment["SHOUBIAN_DEBUG_TRANSLATE"] == "1" {
            FileHandle.standardError.write(("[translate] " + s + "\n").data(using: .utf8)!)
        }
    }

    /// Returns (translated text, HTTP status). status 429/403 means Google is rate limiting us — stop trying.
    private static func googleTranslate(_ text: String, target: String, direct: Bool, timeout: TimeInterval) async -> (text: String?, status: Int) {
        var comps = URLComponents(string: "https://translate.googleapis.com/translate_a/single")
        comps?.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: target),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: text)
        ]
        guard let url = comps?.url else { return (nil, 0) }
        let t0 = Date()
        let r = await httpGetData(url: url, direct: direct, timeout: timeout)
        tlog("google direct=\(direct) chars=\(text.count) status=\(r.status) ms=\(Int(Date().timeIntervalSince(t0) * 1000))")
        guard let data = r.data else { return (nil, r.status) }
        return (parseGoogleTranslateText(data), r.status)
    }

    private static func myMemoryTranslate(_ text: String, target: String) async -> String? {
        var comps = URLComponents(string: "https://api.mymemory.translated.net/get")
        let source = guessSourceCode(text)
        comps?.queryItems = [
            URLQueryItem(name: "q", value: text),
            URLQueryItem(name: "langpair", value: "\(source)|\(target)")
        ]
        guard let url = comps?.url else { return nil }
        let r = await httpGetData(url: url, direct: true, timeout: 12)
        guard let data = r.data,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if (obj["quotaFinished"] as? Bool) == true { return nil }
        guard let resp = obj["responseData"] as? [String: Any], let t = resp["translatedText"] as? String else { return nil }
        let trimmed = t.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.uppercased().contains("MYMEMORY WARNING") else { return nil }
        return trimmed
    }

    /// Translate a batch of lines (newline separated) with Google; `blocked` means Google returned 429/403.
    private static func translateBatchGoogle(_ lines: [String], target: String) async -> (lines: [String]?, blocked: Bool) {
        let joined = lines.joined(separator: "\n")
        let first = await googleTranslate(joined, target: target, direct: false, timeout: 8)
        if first.status == 429 || first.status == 403 { return (nil, true) }
        if let text = first.text {
            var parts = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            while let last = parts.last, last.isEmpty { parts.removeLast() }
            if parts.count == lines.count { return (parts, false) }
        }
        if first.status == 0 || first.status >= 500 {
            let second = await googleTranslate(joined, target: target, direct: true, timeout: 6)
            if second.status == 429 || second.status == 403 { return (nil, true) }
            if let text = second.text {
                var parts = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                while let last = parts.last, last.isEmpty { parts.removeLast() }
                if parts.count == lines.count { return (parts, false) }
            }
        }
        return (nil, false)
    }

    static func translateLines(_ lines: [String], target: String, job: SpeechJob?, onProgress: ((Double) -> Void)? = nil) async -> Result<[String], CutMessageError> {
        guard !lines.isEmpty else { return .failure(CutMessageError(message: "没有可翻译的字幕")) }
        var output: [String] = Array(repeating: "", count: lines.count)
        var index = 0
        var anyOK = false
        var googleBlocked = false
        while index < lines.count {
            if job?.cancelled == true { return .failure(CutMessageError(message: "已停止")) }
            var chunk: [String] = []
            var chars = 0
            let start = index
            while index < lines.count && chunk.count < 20 && chars + lines[index].count < 1200 {
                chunk.append(lines[index])
                chars += lines[index].count
                index += 1
            }
            var translated: [String]? = nil
            if !googleBlocked {
                let batch = await translateBatchGoogle(chunk, target: target)
                if let ok = batch.lines {
                    translated = ok
                    anyOK = true
                } else if batch.blocked {
                    googleBlocked = true
                    tlog("google blocked (429/403) — using MyMemory for the rest")
                }
            }
            if translated == nil {
                var perLine: [String] = []
                var ok = true
                for line in chunk {
                    if job?.cancelled == true { return .failure(CutMessageError(message: "已停止")) }
                    var t: String? = nil
                    if !googleBlocked {
                        let g = await googleTranslate(line, target: target, direct: false, timeout: 6)
                        if g.status == 429 || g.status == 403 {
                            googleBlocked = true
                        } else if let gt = g.text, !gt.isEmpty {
                            t = gt
                        }
                    }
                    if t == nil { t = await myMemoryTranslate(line, target: target) }
                    if let t, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        perLine.append(t.trimmingCharacters(in: .whitespacesAndNewlines))
                    } else {
                        perLine.append(line)
                        ok = false
                    }
                }
                if ok { anyOK = true }
                translated = perLine
            }
            for (offset, value) in (translated ?? chunk).enumerated() where start + offset < output.count {
                output[start + offset] = value
            }
            onProgress?(Double(index) / Double(max(1, lines.count)))
        }
        if !anyOK {
            return .failure(CutMessageError(message: "翻译失败：连不上翻译服务。国内网络请先打开系统代理后再试；原字幕未被改动。"))
        }
        return .success(output)
    }

    // MARK: - 大模型翻译（OpenAI 兼容 /v1/chat/completions）

    struct CutLLMConfig: Equatable {
        var enabled = false
        var baseURL = ""
        var model = ""
        var apiKey = ""
    }

    private static func llmNormalizedBase(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    private static func llmIsLocal(_ url: URL) -> Bool {
        let host = (url.host ?? "").lowercased()
        return host == "127.0.0.1" || host == "localhost" || host == "::1"
    }

    private static func llmSessionConfig(url: URL, timeout: TimeInterval) -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 60
        if llmIsLocal(url) {
            config.connectionProxyDictionary = [:]
        } else {
            applySystemProxy(config)
        }
        return config
    }

    private static func llmGetModels(base: String, apiKey: String) async -> [String] {
        guard let url = URL(string: base + "/models") else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        if !apiKey.isEmpty { req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        let config = llmSessionConfig(url: url, timeout: 8)
        guard let (data, _) = try? await URLSession(configuration: config).data(for: req) else { return [] }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let arr = obj["data"] as? [[String: Any]] else { return [] }
        return arr.compactMap { $0["id"] as? String }.filter { !$0.isEmpty }
    }

    /// 模型字段留空时，自动取 /v1/models 返回的第一个模型。
    private static func llmResolveModel(config: CutLLMConfig, base: String) async -> String? {
        let m = config.model.trimmingCharacters(in: .whitespacesAndNewlines)
        if !m.isEmpty { return m }
        let ids = await llmGetModels(base: base, apiKey: config.apiKey)
        return ids.first
    }

    private static func llmChat(base: String, apiKey: String, model: String, messages: [[String: String]], maxTokens: Int, timeout: TimeInterval) async -> Result<String, CutMessageError> {
        guard let url = URL(string: base + "/chat/completions") else {
            return .failure(CutMessageError(message: "接口地址不对：\(base)"))
        }
        let body: [String: Any] = [
            "model": model,
            "messages": messages,
            "temperature": 0.2,
            "max_tokens": maxTokens,
            "stream": false
        ]
        guard let payload = try? JSONSerialization.data(withJSONObject: body) else {
            return .failure(CutMessageError(message: "请求构造失败"))
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = timeout
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty { req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        req.httpBody = payload
        let config = llmSessionConfig(url: url, timeout: timeout)
        do {
            let (data, resp) = try await URLSession(configuration: config).data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard (200...299).contains(code) else {
                let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                let msg = ((obj?["error"] as? [String: Any])?["message"] as? String)
                    ?? String(data: data.prefix(160), encoding: .utf8) ?? ""
                return .failure(CutMessageError(message: "大模型接口返回 HTTP \(code)：\(msg)"))
            }
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = obj["choices"] as? [[String: Any]],
                  let message = choices.first?["message"] as? [String: Any] else {
                return .failure(CutMessageError(message: "大模型返回格式不认识"))
            }
            var content = (message["content"] as? String) ?? ""
            // 推理模型可能把思考写在 content 的 <think> 标签里，去掉标签外的内容
            if let r = content.range(of: "</think>") { content = String(content[r.upperBound...]) }
            content = content.replacingOccurrences(of: "```", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            if content.isEmpty { return .failure(CutMessageError(message: "大模型返回了空内容（可把 max_tokens 调大或换非推理模型）")) }
            return .success(content)
        } catch {
            return .failure(CutMessageError(message: "连不上大模型接口：\(error.localizedDescription)"))
        }
    }

    /// 解析 "1|译文" / "1. 译文" / "1、译文" 这类按行编号的输出；编号和行数必须与输入一致。
    static func parseLLMNumberedLines(_ text: String, count: Int) -> [String]? {
        let clean = text.replacingOccurrences(of: "```", with: "")
        var map: [Int: String] = [:]
        for raw in clean.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            var digits = ""
            var rest = Substring(line)
            while let c = rest.first, c.isNumber { digits.append(c); rest = rest.dropFirst() }
            guard let n = Int(digits), n >= 1, n <= count else { continue }
            rest = rest.drop(while: { " \t|｜.、:：)）]-".contains($0) })
            let value = String(rest).trimmingCharacters(in: .whitespaces)
            if !value.isEmpty { map[n] = value }
        }
        guard map.count == count else { return nil }
        return (1...count).map { map[$0] ?? "" }
    }

    private static func llmTranslateLines(_ lines: [String], target: CutTranslateTarget, config: CutLLMConfig, job: SpeechJob?, onProgress: ((Double) -> Void)?) async -> Result<[String], CutMessageError> {
        let base = llmNormalizedBase(config.baseURL)
        guard !base.isEmpty else { return .failure(CutMessageError(message: "大模型接口地址是空的")) }
        guard let model = await llmResolveModel(config: config, base: base) else {
            return .failure(CutMessageError(message: "拿不到模型名称：请填「模型」或确认接口的 /models 可用"))
        }
        var output = Array(repeating: "", count: lines.count)
        var index = 0
        var anyOK = false
        let langName = target.rawValue
        while index < lines.count {
            if job?.cancelled == true { return .failure(CutMessageError(message: "已停止")) }
            var chunk: [String] = []
            var chars = 0
            let start = index
            while index < lines.count && chunk.count < 24 && chars + lines[index].count < 1400 {
                chunk.append(lines[index])
                chars += lines[index].count
                index += 1
            }
            let numbered = chunk.enumerated().map { "\($0.offset + 1)|\($0.element)" }.joined(separator: "\n")
            let system = "你是专业的影视字幕翻译。把输入按编号逐行翻译成\(langName)，输出格式固定为「编号|译文」：每行一条、编号连续且与输入行数完全相同；不要合并、不要拆分、不要省略，不要输出解释、注释或多余内容。"
            let messages: [[String: String]] = [
                ["role": "system", "content": system],
                ["role": "user", "content": numbered]
            ]
            var attempt = await llmChat(base: base, apiKey: config.apiKey, model: model, messages: messages, maxTokens: 4096, timeout: 150)
            var parsed: [String]? = nil
            switch attempt {
            case .success(let content):
                parsed = parseLLMNumberedLines(content, count: chunk.count)
                if parsed == nil {
                    // 行数/编号没对上：再要求一次，严格只输出编号|译文
                    let retryMessages: [[String: String]] = [
                        ["role": "system", "content": system + " 只输出 \(chunk.count) 行，格式如 1|译文。不要思考过程。"],
                        ["role": "user", "content": numbered]
                    ]
                    attempt = await llmChat(base: base, apiKey: config.apiKey, model: model, messages: retryMessages, maxTokens: 4096, timeout: 150)
                    if case .success(let content2) = attempt {
                        parsed = parseLLMNumberedLines(content2, count: chunk.count)
                    }
                }
            case .failure(let err):
                return .failure(err)
            }
            if job?.cancelled == true { return .failure(CutMessageError(message: "已停止")) }
            guard let values = parsed, values.count == chunk.count else {
                return .failure(CutMessageError(message: "大模型翻出来的行数和原文对不上（可能把多行合并了），已放弃本轮大模型翻译"))
            }
            for (offset, value) in values.enumerated() where start + offset < output.count {
                output[start + offset] = value
            }
            anyOK = true
            onProgress?(Double(index) / Double(max(1, lines.count)))
        }
        if job?.cancelled == true { return .failure(CutMessageError(message: "已停止")) }
        if !anyOK { return .failure(CutMessageError(message: "大模型没有返回译文")) }
        return .success(output)
    }

    static func llmTranslate(entries: [CutSubtitleEntry], to target: CutTranslateTarget, config: CutLLMConfig, job: SpeechJob? = nil, onProgress: ((Double) -> Void)? = nil) async -> Result<[CutSubtitleEntry], CutMessageError> {
        guard target.code != nil else { return .failure(CutMessageError(message: "请先选择要翻译成的语言")) }
        guard !entries.isEmpty else { return .failure(CutMessageError(message: "没有可翻译的字幕")) }
        let lines = entries.map { $0.text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces) }
        let res = await llmTranslateLines(lines, target: target, config: config, job: job, onProgress: onProgress)
        switch res {
        case .failure(let err):
            return .failure(err)
        case .success(let translated):
            var out: [CutSubtitleEntry] = []
            for (i, e) in entries.enumerated() {
                var copy = e
                if i < translated.count, !translated[i].isEmpty { copy.text = translated[i] }
                out.append(copy)
            }
            return .success(out)
        }
    }

    static func llmTest(config: CutLLMConfig) async -> Result<String, CutMessageError> {
        let base = llmNormalizedBase(config.baseURL)
        guard !base.isEmpty else { return .failure(CutMessageError(message: "请先填接口地址，例如 http://127.0.0.1:18500/v1")) }
        guard let model = await llmResolveModel(config: config, base: base) else {
            return .failure(CutMessageError(message: "连不上接口或拿不到模型列表，请检查地址 / API Key"))
        }
        let t0 = Date()
        let messages: [[String: String]] = [
            ["role": "system", "content": "只回复原文，不要解释。"],
            ["role": "user", "content": "回复两个字：可以"]
        ]
        switch await llmChat(base: base, apiKey: config.apiKey, model: model, messages: messages, maxTokens: 1024, timeout: 60) {
        case .success(let text):
            let ms = Int(Date().timeIntervalSince(t0) * 1000)
            return .success("连接正常 · 模型 \(model) · \(ms) ms")
        case .failure(let err):
            return .failure(err)
        }
    }

    /// 会议纪要：把整段文本翻译成目标语言（保留段落），LLM 输出纯译文。
    static func llmTranslateText(_ text: String, targetLanguage: String, config: CutLLMConfig, job: SpeechJob? = nil, onProgress: ((Double) -> Void)? = nil) async -> Result<String, CutMessageError> {
        let base = llmNormalizedBase(config.baseURL)
        guard !base.isEmpty else { return .failure(CutMessageError(message: L("大模型接口地址是空的"))) }
        guard let model = await llmResolveModel(config: config, base: base) else {
            return .failure(CutMessageError(message: L("拿不到模型名称：请填「模型」或确认接口的 /models 可用")))
        }
        let paras = text.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !paras.isEmpty else { return .failure(CutMessageError(message: L("没有可翻译的文字"))) }
        var chunks: [String] = []
        var cur = ""
        for p in paras {
            if cur.isEmpty {
                cur = p
            } else if cur.count + p.count > 2600 {
                chunks.append(cur)
                cur = p
            } else {
                cur += "\n" + p
            }
        }
        if !cur.isEmpty { chunks.append(cur) }
        var outputs: [String] = []
        for (i, chunk) in chunks.enumerated() {
            if job?.cancelled == true { return .failure(CutMessageError(message: "已停止")) }
            let system = "You are a professional translator. Translate the user's text into \(targetLanguage). Preserve paragraph breaks, names, numbers and formatting. Output only the translation, with no explanations or notes."
            let messages: [[String: String]] = [
                ["role": "system", "content": system],
                ["role": "user", "content": chunk]
            ]
            let r = await llmChat(base: base, apiKey: config.apiKey, model: model, messages: messages, maxTokens: 4096, timeout: 180)
            switch r {
            case .success(let content):
                outputs.append(content.trimmingCharacters(in: .whitespacesAndNewlines))
            case .failure(let err):
                if err.message == "已停止" { return .failure(err) }
                return .failure(err)
            }
            onProgress?(Double(i + 1) / Double(chunks.count))
        }
        let joined = outputs.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !joined.isEmpty else { return .failure(CutMessageError(message: L("大模型没有返回译文"))) }
        return .success(joined)
    }

    static func translate(entries: [CutSubtitleEntry], to target: CutTranslateTarget, job: SpeechJob? = nil, llm: CutLLMConfig? = nil, onProgress: ((Double) -> Void)? = nil) async -> Result<[CutSubtitleEntry], CutMessageError> {
        guard let code = target.code else {
            return .failure(CutMessageError(message: "请先选择要翻译成的语言"))
        }
        guard !entries.isEmpty else { return .failure(CutMessageError(message: "没有可翻译的字幕")) }
        if let llm, llm.enabled {
            let r = await llmTranslate(entries: entries, to: target, config: llm, job: job, onProgress: onProgress)
            switch r {
            case .success:
                return r
            case .failure(let err):
                if err.message == "已停止" { return r }
                tlog("LLM translate failed: \(err.message) — fallback to free engines")
            }
        }
        let lines = entries.map { $0.text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces) }
        let res = await translateLines(lines, target: code, job: job, onProgress: onProgress)
        switch res {
        case .failure(let err):
            return .failure(err)
        case .success(let translated):
            var out: [CutSubtitleEntry] = []
            for (i, e) in entries.enumerated() {
                var copy = e
                if i < translated.count, !translated[i].isEmpty { copy.text = translated[i] }
                out.append(copy)
            }
            return .success(out)
        }
    }

    static func translationSelftest() -> Bool {
        let fixture = #"[[["Hello ","你好",null,null,10],["World","世界",null,null,10]],null,"zh-CN"]"#
        let parsed = parseGoogleTranslateText(Data(fixture.utf8))
        let src1 = guessSourceCode("你好世界")
        let src2 = guessSourceCode("Hello world")
        let src3 = guessSourceCode("こんにちは")
        let src4 = guessSourceCode("안녕하세요")
        let codes = CutTranslateTarget.allCases.compactMap { $0.code }
        let llmPipe = parseLLMNumberedLines("1|你好\n2|世界", count: 2)
        let llmDot = parseLLMNumberedLines("1. 你好\n2、世界", count: 2)
        let llmShort = parseLLMNumberedLines("1|只有一行", count: 2)
        let ok = parsed == "Hello World" && src1 == "zh-CN" && src2 == "en" && src3 == "ja" && src4 == "ko"
            && codes == ["zh-CN", "en", "ja", "ko"]
            && llmPipe == ["你好", "世界"] && llmDot == ["你好", "世界"] && llmShort == nil
        print("SELFTEST videoCut translate parsed=\(parsed ?? "nil") src=\(src1),\(src2),\(src3),\(src4) targets=\(codes.count) llm=\(llmPipe?.count ?? 0),\(llmDot?.count ?? 0),\(llmShort == nil ? "mismatch-ok" : "bad")")
        return ok
    }

    // MARK: recut selftest helpers

    static func subtitleSelftest() -> Bool {
        let srt = "1\n00:00:00,500 --> 00:00:02,000\n你好，手边\n\n2\n00:00:02,500 --> 00:00:04,250\n第二句字幕\n换行测试\n"
        let entries = parseSRT(srt)
        let again = parseSRT(buildSRT(entries))
        let ass = buildASS(entries: entries, size: .medium, width: 1920, height: 1080)
        let ok = entries.count == 2 && abs(entries[0].start - 0.5) < 0.001 && abs(entries[0].end - 2.0) < 0.001
            && entries[0].text == "你好，手边" && entries[1].text.contains("换行测试")
            && again.count == 2 && again[1].text == entries[1].text
            && ass.contains("PlayResY: 1080") && ass.contains("Fontsize") && ass.contains("你好，手边")
            && ass.contains("\\N换行测试") && ass.contains("Dialogue: 0,0:00:00.50,0:00:02.00,Default")
        print("SELFTEST videoCut srt entries=\(entries.count) roundtrip=\(again.count) ass_lines=\(ass.split(separator: "\n").filter { $0.hasPrefix("Dialogue:") }.count)")
        return ok
    }

    // MARK: selftest fixture

    static func selftest() -> Bool {
        // 10 s clip: silence at 2–4 s, 6–7 s and a short 0.3 s gap at 8–8.3 s.
        var levels = [Double](repeating: -18, count: 500)
        for i in 100..<200 { levels[i] = -80 }
        for i in 300..<350 { levels[i] = -80 }
        for i in 400..<415 { levels[i] = -80 }
        let a = analyzeLevels(levels, duration: 10.0, mode: .refined)
        let steady = analyzeLevels(levels, duration: 10.0, mode: .steady)
        let compact = analyzeLevels(levels, duration: 10.0, mode: .compact)
        let cutClean = !a.segments.contains(where: { $0.start < 3.9 && $0.end > 2.06 })
        let ok = a.canCut && abs(a.keptDuration - 7.0) < 0.2 && steady.canCut && compact.canCut
            && a.speechDb > a.blankDb && cutClean && a.segments.count >= 3
            && steady.keptDuration > a.keptDuration
        print("SELFTEST videoCut speech=\(String(format: "%.0f", a.speechDb)) blank=\(String(format: "%.0f", a.blankDb)) kept=\(String(format: "%.2f", a.keptDuration)) steady=\(String(format: "%.2f", steady.keptDuration)) compact=\(String(format: "%.2f", compact.keptDuration)) segments=\(a.segments.count)")
        return ok && subtitleSelftest() && translationSelftest()
    }
}
