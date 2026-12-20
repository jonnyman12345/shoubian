import Foundation
import AppKit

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

struct CutReviewIssue: Identifiable {
    let id = UUID()
    let level: String      // "注意" | "提示"
    let title: String
    let detail: String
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
        return ok
    }
}
