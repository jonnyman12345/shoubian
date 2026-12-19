import SwiftUI
import AppKit
import Foundation
import CFNetwork

// MARK: - Models

enum VideoDownloadQuality: String, CaseIterable, Identifiable {
    case best = "最佳画质"
    case p1080 = "1080p"
    case p720 = "720p"
    case p480 = "480p"
    case p360 = "360p"
    case audio = "仅音频（M4A）"

    var id: String { rawValue }

    var heightLimit: Int? {
        switch self {
        case .p1080: return 1080
        case .p720: return 720
        case .p480: return 480
        case .p360: return 360
        default: return nil
        }
    }

    var isAudio: Bool { self == .audio }

    /// 有 ffmpeg 时可合并的最佳视频 + 音频（优先 H.264/AVC 的 MP4，兼容性最好）。
    var formatSelector: String {
        if isAudio { return "ba[ext=m4a]/ba" }
        if let h = heightLimit {
            return "bv*[height<=\(h)][ext=mp4][vcodec^=avc1]+ba[ext=m4a]/bv*[height<=\(h)][ext=mp4]+ba[ext=m4a]/bv*[height<=\(h)]+ba/b[height<=\(h)]/b"
        }
        return "bv*[ext=mp4][vcodec^=avc1]+ba[ext=m4a]/bv*[ext=mp4]+ba[ext=m4a]/bv*+ba/b"
    }

    /// 无 ffmpeg 时退回单文件格式（画质通常最高 720p）。
    var fallbackSelector: String {
        if isAudio { return "ba[ext=m4a]/ba" }
        if let h = heightLimit {
            return "b[height<=\(h)][ext=mp4]/b[height<=\(h)]/b"
        }
        return "b[ext=mp4]/b"
    }

    var note: String {
        switch self {
        case .best: return "自动选择源视频最高画质（需要 ffmpeg 合并音视频）"
        case .p1080: return "最高 1080p；源视频不足时自动取较低分辨率"
        case .p720: return "最高 720p，体积更小"
        case .p480: return "最高 480p"
        case .p360: return "最高 360p，最省流量"
        case .audio: return "只下载音频（M4A），适合播客 / 音乐"
        }
    }
}

enum VideoCookieSource: String, CaseIterable, Identifiable {
    case none = "不使用"
    case chrome = "Chrome"
    case safari = "Safari"
    case edge = "Edge"
    case firefox = "Firefox"
    case brave = "Brave"

    var id: String { rawValue }

    var browserKey: String? {
        switch self {
        case .none: return nil
        case .chrome: return "chrome"
        case .safari: return "safari"
        case .edge: return "edge"
        case .firefox: return "firefox"
        case .brave: return "brave"
        }
    }
}

struct VideoInfo: Equatable {
    var title: String
    var uploader: String
    var duration: Double
    var extractor: String
    var thumbnail: URL?
    var webpage: URL?

    var platformName: String {
        let e = extractor.lowercased()
        if e.contains("youtube") { return "YouTube" }
        if e.contains("xiaohongshu") { return "小红书" }
        if e.contains("douyin") { return "抖音" }
        if e.contains("tiktok") { return "TikTok" }
        if e.contains("bilibili") { return "哔哩哔哩" }
        if e.contains("weibo") { return "微博" }
        if e.contains("twitter") { return "X / Twitter" }
        if e.contains("instagram") { return "Instagram" }
        if e.contains("facebook") { return "Facebook" }
        if e.contains("vimeo") { return "Vimeo" }
        if e.contains("xiaoyuzhou") { return "小宇宙" }
        return extractor.capitalized
    }

    var durationText: String {
        let total = Int(duration.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }
}

// MARK: - Engine

enum VideoEngine {
    struct RunResult {
        let code: Int32
        let output: String
        let lines: [String]
    }

    static var bundledYTDlp: URL? {
        if let res = Bundle.main.resourceURL {
            let p = res.appendingPathComponent("bin/yt-dlp")
            if FileManager.default.isExecutableFile(atPath: p.path) { return p }
        }
        for p in ["/opt/homebrew/bin/yt-dlp", "/usr/local/bin/yt-dlp"] {
            if FileManager.default.isExecutableFile(atPath: p) { return URL(fileURLWithPath: p) }
        }
        return nil
    }

    static func ffmpegDirectory() -> String? {
        for d in ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"] {
            let f = d + "/ffmpeg"
            if FileManager.default.isExecutableFile(atPath: f) { return d }
        }
        return nil
    }

    static func systemProxy() -> String {
        guard let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any] else { return "" }
        let httpOn = (settings[kCFNetworkProxiesHTTPEnable as String] as? Int) ?? 0
        let httpsOn = (settings[kCFNetworkProxiesHTTPSEnable as String] as? Int) ?? 0
        let host = (settings[kCFNetworkProxiesHTTPSProxy as String] as? String)
            ?? (settings[kCFNetworkProxiesHTTPProxy as String] as? String) ?? ""
        let port = (settings[kCFNetworkProxiesHTTPSPort as String] as? Int)
            ?? (settings[kCFNetworkProxiesHTTPPort as String] as? Int) ?? 0
        if (httpOn == 1 || httpsOn == 1), !host.isEmpty, port > 0 {
            return "http://\(host):\(port)"
        }
        return ""
    }

    static func run(executable: URL, args: [String], timeout: TimeInterval? = nil,
                    onStart: ((Process) -> Void)? = nil, onLine: ((String) -> Void)? = nil) -> RunResult {
        let p = Process()
        p.executableURL = executable
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        var buffer = Data()
        var allLines: [String] = []
        let lock = NSLock()
        pipe.fileHandleForReading.readabilityHandler = { fh in
            let d = fh.availableData
            if d.isEmpty { return }
            lock.lock()
            buffer.append(d)
            var newLines: [String] = []
            while let idx = buffer.firstIndex(of: 0x0A) {
                let lineData = buffer.subdata(in: buffer.startIndex..<idx)
                buffer.removeSubrange(buffer.startIndex...idx)
                if let s = String(data: lineData, encoding: .utf8) {
                    let clean = s.hasSuffix("\r") ? String(s.dropLast()) : s
                    newLines.append(clean)
                }
            }
            allLines.append(contentsOf: newLines)
            lock.unlock()
            if let onLine, !newLines.isEmpty {
                for l in newLines { onLine(l) }
            }
        }
        do {
            try p.run()
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            return RunResult(code: -1, output: "无法启动 \(executable.lastPathComponent)：\(error.localizedDescription)", lines: [])
        }
        onStart?(p)
        if let timeout {
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                if p.isRunning { p.terminate() }
            }
        }
        p.waitUntilExit()
        pipe.fileHandleForReading.readabilityHandler = nil
        lock.lock()
        let rest = buffer
        buffer.removeAll()
        let tailText = String(data: rest, encoding: .utf8) ?? ""
        let tailLines = tailText.split(separator: "\n").map { String($0).replacingOccurrences(of: "\r", with: "") }.filter { !$0.isEmpty }
        if !tailLines.isEmpty { allLines.append(contentsOf: tailLines) }
        lock.unlock()
        if let onLine, !tailLines.isEmpty {
            for l in tailLines { onLine(l) }
        }
        return RunResult(code: p.terminationStatus, output: allLines.joined(separator: "\n"), lines: allLines)
    }

    static func infoArgs(url: String, proxy: String, cookieSource: VideoCookieSource) -> [String] {
        var a = ["--no-update", "--no-playlist", "--no-warnings", "--skip-download", "--proxy", proxy]
        if let key = cookieSource.browserKey { a += ["--cookies-from-browser", key] }
        a += ["--print", "%(title)s\u{1F}%(uploader)s\u{1F}%(duration)s\u{1F}%(extractor)s\u{1F}%(thumbnail)s\u{1F}%(webpage_url)s", url]
        return a
    }

    /// 从分享文案中提取第一个链接（含不带 scheme 的短链）。
    static func extractURL(from text: String) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = t.range(of: #"https?://[^\s，。、！？；：“”‘’（）【】《》]+"#, options: .regularExpression) {
            return String(t[r]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;)]}>\"'"))
        }
        if let r = t.range(of: #"(?:v\.douyin\.com|xhslink\.com)/[A-Za-z0-9/_\-.]+"#, options: .regularExpression) {
            return "https://" + String(t[r])
        }
        return t
    }

    static func isShortLink(_ urlString: String) -> Bool {
        guard let host = URL(string: urlString)?.host?.lowercased() else { return false }
        return ["v.douyin.com", "xhslink.com", "www.xhslink.com"].contains(host)
    }

    /// 把短链 / 分享跳转结果规范化为 yt-dlp 提取器认识的 URL。
    static func normalizeVideoURL(_ urlString: String) -> String {
        guard let host = URL(string: urlString)?.host?.lowercased() else { return urlString }
        if host.hasSuffix("douyin.com") || host.hasSuffix("iesdouyin.com") {
            for pattern in [#"/video/(\d+)"#, #"modal_id=(\d+)"#, #"aweme_id=(\d+)"#] {
                if let r = urlString.range(of: pattern, options: .regularExpression) {
                    let digits = String(urlString[r]).filter { $0.isNumber }
                    if !digits.isEmpty { return "https://www.douyin.com/video/\(digits)" }
                }
            }
            return urlString
        }
        // 小红书：保留 xsec_token 等参数（部分笔记没有 token 无法访问）
        return urlString
    }

    /// 展开 v.douyin.com / xhslink.com 等短链（curl 跟随跳转）。
    static func resolveRedirect(_ urlString: String, proxy: String) -> String {
        let curl = URL(fileURLWithPath: "/usr/bin/curl")
        var args = ["-sSL", "-o", "/dev/null", "-w", "%{url_effective}", "--max-time", "15",
                    "-A", "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"]
        if !proxy.isEmpty { args += ["--proxy", proxy] }
        args.append(urlString)
        let res = run(executable: curl, args: args, timeout: 20)
        let out = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
        if res.code == 0, out.hasPrefix("http") { return out }
        return urlString
    }

    static func downloadArgs(url: String, quality: VideoDownloadQuality, outputDir: URL,
                             proxy: String, cookieSource: VideoCookieSource, ffmpegDir: String?) -> [String] {
        var a = ["--no-update", "--no-playlist", "--no-warnings", "--newline", "--progress",
                 "--proxy", proxy, "--no-mtime",
                 "-o", outputDir.appendingPathComponent("%(title).150s.%(ext)s").path]
        if let key = cookieSource.browserKey { a += ["--cookies-from-browser", key] }
        if let dir = ffmpegDir {
            a += ["--ffmpeg-location", dir]
            a += ["-f", quality.formatSelector]
            if !quality.isAudio { a += ["--merge-output-format", "mp4"] }
        } else {
            a += ["-f", quality.fallbackSelector]
        }
        a += ["--print", "after_move:filepath", url]
        return a
    }

    static func parseInfoOutput(_ output: String) -> VideoInfo? {
        func clean(_ v: String) -> String {
            let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
            if t == "NA" || t == "N/A" || t == "None" { return "" }
            return t
        }
        for line in output.split(separator: "\n").reversed() {
            let s = String(line)
            guard s.contains("\u{1F}") else { continue }
            let parts = s.components(separatedBy: "\u{1F}")
            guard parts.count >= 4 else { continue }
            let title = clean(parts[0])
            let uploader = clean(parts[1])
            let duration = Double(clean(parts[2])) ?? 0
            let extractor = clean(parts[3])
            let thumb = parts.count > 4 ? clean(parts[4]) : ""
            let web = parts.count > 5 ? clean(parts[5]) : ""
            return VideoInfo(
                title: title.isEmpty ? "未命名视频" : title,
                uploader: uploader,
                duration: duration,
                extractor: extractor,
                thumbnail: URL(string: thumb),
                webpage: URL(string: web)
            )
        }
        return nil
    }

    static func parseProgress(_ line: String) -> Double? {
        guard let r = line.range(of: #"^\[download\]\s+(\d+(?:\.\d+)?)%"#, options: .regularExpression) else { return nil }
        let segment = String(line[r])
            .replacingOccurrences(of: "[download]", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard let pctPart = segment.components(separatedBy: "%").first,
              let v = Double(pctPart) else { return nil }
        return min(1, max(0, v / 100.0))
    }

    static func parseOutputPath(from lines: [String], outputDir: URL) -> URL? {
        for l in lines.reversed() {
            let t = l.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("/"), FileManager.default.fileExists(atPath: t) {
                var isDir: ObjCBool = false
                if FileManager.default.fileExists(atPath: t, isDirectory: &isDir), !isDir.boolValue {
                    return URL(fileURLWithPath: t)
                }
            }
        }
        for l in lines.reversed() {
            if let r = l.range(of: "Merging formats into \"") {
                let rest = l[r.upperBound...]
                if let q = rest.firstIndex(of: "\"") {
                    let p = String(rest[..<q])
                    if FileManager.default.fileExists(atPath: p) { return URL(fileURLWithPath: p) }
                }
            }
        }
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: outputDir, includingPropertiesForKeys: [.contentModificationDateKey]) else { return nil }
        let candidates = files.filter {
            let n = $0.lastPathComponent
            return !n.hasSuffix(".part") && !n.hasSuffix(".ytdl") && !n.hasPrefix(".")
        }
        return candidates.max { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da < db
        }
    }

    static func friendlyError(_ lines: [String], fallback: String) -> String {
        let text = lines.joined(separator: "\n").lowercased()
        let errorLine = lines.last(where: { $0.contains("ERROR") })?
            .replacingOccurrences(of: "ERROR: ", with: "")
            .trimmingCharacters(in: .whitespaces) ?? ""
        let detail = errorLine.isEmpty ? "" : "（" + String(errorLine.prefix(120)) + "）"
        if text.contains("unsupported url") {
            return "暂不支持该链接，请尝试粘贴视频页面链接（不是短链或小程序链接）"
        }
        if text.contains("no video formats found") {
            return "该笔记没有可下载的视频，或链接缺少访问令牌 / 需要登录（可尝试右侧从浏览器读取 Cookie）"
        }
        if text.contains("fresh cookies") || text.contains("s_v_web_id") {
            return "抖音需要浏览器 Cookie：请先在浏览器打开 douyin.com（或登录），再在右侧选择对应浏览器"
        }
        if text.contains("sign in to confirm") || text.contains("login required") || text.contains("cookies") {
            return "该视频需要登录，请在右侧选择「从浏览器读取 Cookie」后重试"
        }
        if text.contains("private video") { return "私密视频无法下载" }
        if text.contains("video unavailable") || text.contains("this video is unavailable") {
            return "视频不可用（可能已删除，或当前地区无法访问）"
        }
        if text.contains("proxy") || text.contains("timed out") || text.contains("connection") || text.contains("network is unreachable") {
            return "网络连接失败，请检查右侧代理设置" + detail
        }
        if text.contains("ffmpeg") || text.contains("ffprobe") {
            return "缺少 ffmpeg，无法合并高清视频：请安装 ffmpeg 或降低清晰度" + detail
        }
        if text.contains("requested format is not available") {
            return "没有符合该清晰度的格式，请改选「最佳画质」或较低清晰度"
        }
        return fallback + detail
    }
}

// MARK: - Store

@MainActor
final class VideoDownloadStore: ObservableObject {
    @Published var urlText = ""
    @Published var info: VideoInfo?
    @Published var isParsing = false
    @Published var isDownloading = false
    @Published var progress: Double = 0
    @Published var statusText = ""
    @Published var errorMessage: String?
    @Published var quality: VideoDownloadQuality = .best
    @Published var outputDir: URL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads", isDirectory: true)
    @Published var useProxy = true
    @Published var proxyText: String = VideoEngine.systemProxy()
    @Published var cookieSource: VideoCookieSource = .none
    @Published var revealAfter = true
    @Published var lastOutputURL: URL?
    private var parseSeq = 0
    private var dlProcess: Process?
    private var cancelRequested = false
    private var lastParsedURL: String = ""

    var effectiveProxy: String {
        let t = proxyText.trimmingCharacters(in: .whitespacesAndNewlines)
        return (useProxy && !t.isEmpty) ? t : ""
    }

    func parse() {
        let extracted = VideoEngine.extractURL(from: urlText)
        guard !extracted.isEmpty, extracted.lowercased().hasPrefix("http") else {
            errorMessage = "请先粘贴视频链接或分享文案"
            return
        }
        guard let exe = VideoEngine.bundledYTDlp else {
            errorMessage = "缺少 yt-dlp 组件（应用资源不完整）"
            return
        }
        guard !isParsing && !isDownloading else { return }
        parseSeq += 1
        let seq = parseSeq
        isParsing = true
        errorMessage = nil
        info = nil
        statusText = "正在解析链接…"
        let proxy = effectiveProxy
        let cookies = cookieSource
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // 展开分享短链（v.douyin.com / xhslink.com），并规范化为提取器可识别的 URL
            var target = extracted
            if VideoEngine.isShortLink(target) {
                target = VideoEngine.resolveRedirect(target, proxy: proxy)
            }
            target = VideoEngine.normalizeVideoURL(target)
            DispatchQueue.main.async {
                guard let self, seq == self.parseSeq else { return }
                self.urlText = target
            }
            let args = VideoEngine.infoArgs(url: target, proxy: proxy, cookieSource: cookies)
            let res = VideoEngine.run(executable: exe, args: args, timeout: 45)
            DispatchQueue.main.async {
                guard let self, seq == self.parseSeq else { return }
                self.isParsing = false
                if res.code == 0, let parsed = VideoEngine.parseInfoOutput(res.output) {
                    self.lastParsedURL = target
                    self.info = parsed
                    self.statusText = ""
                } else {
                    self.statusText = ""
                    self.errorMessage = VideoEngine.friendlyError(res.lines, fallback: "解析失败，请检查链接是否正确")
                }
            }
        }
    }

    func clearInfo() {
        parseSeq += 1
        lastParsedURL = ""
        info = nil
        errorMessage = nil
        statusText = ""
        isParsing = false
        progress = 0
    }

    func download() {
        guard let info else {
            errorMessage = "请先解析视频链接"
            return
        }
        guard let exe = VideoEngine.bundledYTDlp else {
            errorMessage = "缺少 yt-dlp 组件（应用资源不完整）"
            return
        }
        guard !isDownloading else { return }
        let url = lastParsedURL.isEmpty
            ? ((info.webpage?.absoluteString).flatMap { $0.isEmpty ? nil : $0 } ?? VideoEngine.extractURL(from: urlText))
            : lastParsedURL
        do {
            try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        } catch {
            errorMessage = "无法创建保存目录：\(error.localizedDescription)"
            return
        }
        let outDir = outputDir
        let args = VideoEngine.downloadArgs(url: url, quality: quality, outputDir: outDir,
                                            proxy: effectiveProxy, cookieSource: cookieSource,
                                            ffmpegDir: VideoEngine.ffmpegDirectory())
        isDownloading = true
        cancelRequested = false
        progress = 0
        statusText = "正在下载…"
        errorMessage = nil
        lastOutputURL = nil
        dlProcess = nil
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = VideoEngine.run(executable: exe, args: args, timeout: nil,
                                      onStart: { p in
                DispatchQueue.main.async { self?.dlProcess = p }
            }, onLine: { line in
                if let p = VideoEngine.parseProgress(line) {
                    DispatchQueue.main.async {
                        self?.progress = p
                        self?.statusText = "正在下载 \(Int((p * 100).rounded()))%"
                    }
                } else if line.contains("[Merger]") || line.contains("[ExtractAudio]") || line.contains("Merging") {
                    DispatchQueue.main.async {
                        self?.progress = 1
                        self?.statusText = "正在合并音视频…"
                    }
                }
            })
            DispatchQueue.main.async {
                guard let self else { return }
                self.dlProcess = nil
                self.isDownloading = false
                if res.code == 0 {
                    self.progress = 1
                    if let path = VideoEngine.parseOutputPath(from: res.lines, outputDir: outDir) {
                        self.lastOutputURL = path
                        self.statusText = "下载完成"
                    } else {
                        self.errorMessage = "下载完成，但没有找到输出文件"
                        self.statusText = ""
                    }
                } else if self.cancelRequested {
                    self.statusText = "已取消"
                    self.errorMessage = nil
                } else {
                    self.statusText = ""
                    self.errorMessage = VideoEngine.friendlyError(res.lines, fallback: "下载失败")
                }
            }
        }
    }

    func cancel() {
        cancelRequested = true
        if let p = dlProcess, p.isRunning {
            p.terminate()
        }
    }

    /// Local sample for UI previews (`--video-demo`), no network.
    func loadDemo() {
        parseSeq += 1
        urlText = "https://www.youtube.com/watch?v=jNQXAC9IVRw"
        info = VideoInfo(
            title: "示例视频：海岸线延时摄影 4K 演示片段",
            uploader: "@shoubian_demo",
            duration: 95,
            extractor: "youtube",
            thumbnail: nil,
            webpage: URL(string: "https://www.youtube.com/watch?v=jNQXAC9IVRw")
        )
        isParsing = false
        isDownloading = true
        progress = 0.42
        statusText = "正在下载 42%"
        errorMessage = nil
        lastOutputURL = nil
        quality = .p720
    }
}
