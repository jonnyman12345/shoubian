import Foundation
import SwiftUI
import AppKit
import CryptoKit

/// 新版本信息（来自 GitHub Releases 或测试用 feed JSON）
struct UpdateInfo: Identifiable, Equatable {
    let id = UUID()
    var version: String
    var tag: String
    var notes: String
    var assetName: String
    var assetURL: URL
    var size: Int64
    var digest: String?
    var isPrerelease: Bool = false
}

enum UpdateError: LocalizedError {
    case network(String)
    case noAsset
    case badFeed
    case download(String)
    case checksumMismatch
    case mountFailed(String)
    case badApp
    case notWritable

    var errorDescription: String? {
        switch self {
        case .network(let m): return m
        case .noAsset: return "发布里没有找到可下载的 DMG"
        case .badFeed: return "更新源格式不对"
        case .download(let m): return m
        case .checksumMismatch: return "安装包校验失败（SHA-256 不一致）"
        case .mountFailed(let m): return "挂载 DMG 失败：\(m)"
        case .badApp: return "安装包里没有找到手边 app"
        case .notWritable: return "手边所在文件夹没有写入权限，请把 app 拖到「应用程序」后再更新"
        }
    }
}

enum UpdateEngine {
    /// 默认查 GitHub Releases 最新版；测试时可用环境变量 SHOUBIAN_UPDATE_FEED 指向本地 JSON。
    static var feedURL: URL {
        if let s = ProcessInfo.processInfo.environment["SHOUBIAN_UPDATE_FEED"], let u = URL(string: s) {
            return u
        }
        return URL(string: "https://api.github.com/repos/jonnyman12345/shoubian/releases/latest")!
    }

    static var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.0.0"
    }

    /// 当前进程架构：决定更新时选 arm64 还是 x86_64 安装包。
    static var isAppleSilicon: Bool {
        #if arch(arm64)
        return true
        #else
        return false
        #endif
    }

    static var preferredAssetToken: String { isAppleSilicon ? "arm64" : "x86_64" }

    static func isPreferredAsset(_ name: String) -> Bool {
        let lower = name.lowercased()
        if isAppleSilicon { return lower.contains("arm64") }
        return lower.contains("x86_64") || lower.contains("x64") || lower.contains("intel")
    }

    static func compareVersions(_ a: String, _ b: String) -> Int {
        func parts(_ s: String) -> [Int] {
            s.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
                .split(whereSeparator: { $0 == "." || $0 == "-" || $0 == "_" })
                .map { Int($0.prefix(while: { $0.isNumber })) ?? 0 }
        }
        let pa = parts(a), pb = parts(b)
        let n = max(pa.count, pb.count)
        for i in 0..<n {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }

    static func isNewer(_ remote: String, than local: String) -> Bool {
        compareVersions(remote, local) > 0
    }

    /// 从资源文件名里取版本号（如 Shoubian-0.31.2-arm64.dmg → 0.31.2）；
    /// 取不到时回退到 release tag。这样三端共用同一个 Release tag 时，
    /// macOS 版仍能按 DMG 文件名判断是否有新版本。
    static func versionFromAssetName(_ name: String, fallback: String) -> String {
        for part in name.replacingOccurrences(of: "_", with: "-").split(separator: "-") {
            let s = String(part)
            guard let first = s.first, first.isNumber, s.contains(".") else { continue }
            if s.allSatisfy({ $0.isNumber || $0 == "." }) { return s }
        }
        return fallback
    }

    static func fetchLatest(feed: URL) async throws -> UpdateInfo {
        // 默认发布源（api.github.com）只通过镜像查询版本，不直接访问 GitHub。
        if feed.host?.lowercased() == "api.github.com" {
            let forceWeb = ProcessInfo.processInfo.environment["SHOUBIAN_UPDATE_FORCE_WEB"] == "1"
            if forceWeb { return try await fetchLatestFromWeb() }
            var lastError: Error = UpdateError.network("镜像查询失败")
            for m in mirrorURLs(for: feed) {
                do { return try await fetchLatestJSON(feed: m) } catch { lastError = error }
            }
            if let web = try? await fetchLatestFromWeb() { return web }
            throw lastError
        }
        return try await fetchLatestJSON(feed: feed)
    }

    /// 从公开网页获取最新版本（releases/latest 重定向拿到 tag，再读 expanded_assets 拿 DMG 文件名）。
    /// 页面与资源列表都只通过 ghproxy.net 镜像访问，不直连 GitHub。
    static func fetchLatestFromWeb() async throws -> UpdateInfo {
        let ua = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
        let canonicalLatest = "https://github.com/jonnyman12345/shoubian/releases/latest"
        guard let latest = URL(string: "https://ghproxy.net/" + canonicalLatest) else { throw UpdateError.badFeed }
        var req = URLRequest(url: latest)
        req.timeoutInterval = 15
        req.setValue(ua, forHTTPHeaderField: "User-Agent")
        let (_, resp) = try await URLSession.shared.data(for: req)
        guard let finalURL = resp.url else { throw UpdateError.badFeed }
        let comps = finalURL.pathComponents
        guard let tagIdx = comps.firstIndex(of: "tag"), tagIdx + 1 < comps.count else { throw UpdateError.badFeed }
        let tag = comps[tagIdx + 1]
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        var assetName = "Shoubian-\(version)-\(preferredAssetToken).dmg"
        let canonicalExp = "https://github.com/jonnyman12345/shoubian/releases/expanded_assets/\(tag)"
        if let expURL = URL(string: "https://ghproxy.net/" + canonicalExp) {
            var er = URLRequest(url: expURL)
            er.timeoutInterval = 15
            er.setValue(ua, forHTTPHeaderField: "User-Agent")
            if let (data, _) = try? await URLSession.shared.data(for: er),
               let html = String(data: data, encoding: .utf8) {
                let ns = html as NSString
                let regex = try? NSRegularExpression(pattern: "href=\"([^\"]*\\.dmg)\"", options: [])
                var cands: [String] = []
                regex?.enumerateMatches(in: html, range: NSRange(location: 0, length: ns.length)) { m, _, _ in
                    if let m, m.numberOfRanges > 1 { cands.append(ns.substring(with: m.range(at: 1))) }
                }
                if let pick = cands.first(where: { isPreferredAsset($0) }) {
                    let abs = pick.hasPrefix("http") ? pick : "https://github.com" + (pick.hasPrefix("/") ? pick : "/" + pick)
                    if let u = URL(string: abs.removingPercentEncoding ?? abs), u.pathExtension.lowercased() == "dmg" {
                        assetName = u.lastPathComponent
                    }
                }
            }
        }
        // 只保存标准 GitHub Release 地址，真正下载时统一由 mirrorURLs 包装成镜像地址。
        let assetURL = URL(string: "https://github.com/jonnyman12345/shoubian/releases/download/\(tag)/\(assetName)")!
        let notes = LF("更新说明：%@", "https://github.com/jonnyman12345/shoubian/releases/tag/\(tag)")
        let assetVersion = versionFromAssetName(assetName, fallback: version)
        return UpdateInfo(version: assetVersion,
                          tag: tag,
                          notes: notes,
                          assetName: assetName,
                          assetURL: assetURL,
                          size: 0,
                          digest: nil,
                          isPrerelease: false)
    }

    static func fetchLatestJSON(feed: URL) async throws -> UpdateInfo {
        var req = URLRequest(url: feed)
        req.timeoutInterval = 8
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Shoubian-\(currentVersion)", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            throw UpdateError.network("HTTP \(http.statusCode)")
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw UpdateError.badFeed
        }
        if let message = obj["message"] as? String, obj["tag_name"] == nil {
            throw UpdateError.network(message)
        }
        let tag = (obj["tag_name"] as? String) ?? (obj["version"] as? String) ?? ""
        if tag.isEmpty { throw UpdateError.badFeed }
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let notes = (obj["body"] as? String) ?? ""
        let assets = (obj["assets"] as? [[String: Any]]) ?? []
        var best: [String: Any]?
        for a in assets {
            let name = (a["name"] as? String) ?? ""
            guard name.lowercased().hasSuffix(".dmg") else { continue }
            if isPreferredAsset(name) { best = a; break }
            let lower = name.lowercased()
            if best == nil && !lower.contains("arm64") && !lower.contains("x86_64") && !lower.contains("x64") { best = a }
        }
        guard let asset = best,
              let name = asset["name"] as? String,
              let urlStr = asset["browser_download_url"] as? String,
              let url = URL(string: urlStr) else {
            throw UpdateError.noAsset
        }
        let assetVersion = versionFromAssetName(name, fallback: version)
        return UpdateInfo(version: assetVersion,
                          tag: tag,
                          notes: notes,
                          assetName: name,
                          assetURL: url,
                          size: (asset["size"] as? NSNumber)?.int64Value ?? 0,
                          digest: asset["digest"] as? String,
                          isPrerelease: (obj["prerelease"] as? Bool) ?? false)
    }

    static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let data = try handle.read(upToCount: 1 << 20) ?? Data()
            if data.isEmpty { break }
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func verifySHA256(_ url: URL, digest: String?) throws {
        guard let d = digest, d.hasPrefix("sha256:") else { return }
        let expected = String(d.dropFirst("sha256:".count)).lowercased()
        let actual = try sha256(of: url)
        if actual != expected { throw UpdateError.checksumMismatch }
    }

    /// GitHub 直链的国内加速镜像候选（gh-proxy.org 已验证可下载 Release 文件 / 转发 API）
    static func mirrorURLs(for url: URL) -> [URL] {
        let s = url.absoluteString
        guard s.hasPrefix("https://github.com/") || s.hasPrefix("https://api.github.com/") ||
              s.hasPrefix("https://objects.githubusercontent.com/") else { return [] }
        var out: [URL] = []
        if let u = URL(string: "https://gh-proxy.org/" + s) { out.append(u) }
        if s.hasPrefix("https://github.com/"), let u = URL(string: "https://ghproxy.net/" + s) { out.append(u) }
        return out
    }

    static func download(_ info: UpdateInfo, to dest: URL, onProgress: @escaping (Double) -> Void) async throws {
        // 文件只通过国内镜像下载，不使用 GitHub 直连兜底
        let mirrors = mirrorURLs(for: info.assetURL)
        guard !mirrors.isEmpty else {
            throw UpdateError.download(L("没有可用的镜像下载地址"))
        }
        var lastError: Error = UpdateError.download(L("镜像下载失败，请稍后重试"))
        for (idx, url) in mirrors.enumerated() {
            try? FileManager.default.removeItem(at: dest)
            let downloader = UpdateDownloader(destination: dest, onProgress: onProgress)
            do {
                try await downloader.start(url: url)
                return
            } catch {
                lastError = error
                if idx + 1 < mirrors.count { onProgress(0) }
            }
        }
        throw lastError
    }

    private static func run(_ exe: String, _ args: [String]) async -> (Int32, String) {
        await withCheckedContinuation { cont in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: exe)
            p.arguments = args
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = pipe
            do {
                try p.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                cont.resume(returning: (p.terminationStatus, String(decoding: data, as: UTF8.self)))
            } catch {
                cont.resume(returning: (-1, error.localizedDescription))
            }
        }
    }

    /// 挂载 DMG，把里面的 .app 拷到工作目录，返回拷贝后的 app 路径。
    static func stageApp(fromDMG dmg: URL, workDir: URL) async throws -> URL {
        let fm = FileManager.default
        let mp = workDir.appendingPathComponent("mnt")
        try? fm.createDirectory(at: mp, withIntermediateDirectories: true)
        let (code, out) = await run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mp.path, dmg.path])
        guard code == 0 else { throw UpdateError.mountFailed(out.suffix(200).description) }
        defer {
            Task { _ = await run("/usr/bin/hdiutil", ["detach", mp.path, "-quiet"]) }
        }
        guard let items = try? fm.contentsOfDirectory(at: mp, includingPropertiesForKeys: nil),
              let app = items.first(where: { $0.pathExtension == "app" }) else {
            throw UpdateError.badApp
        }
        let dstDir = workDir.appendingPathComponent("staged")
        try? fm.createDirectory(at: dstDir, withIntermediateDirectories: true)
        let dst = dstDir.appendingPathComponent(app.lastPathComponent)
        try? fm.removeItem(at: dst)
        try fm.copyItem(at: app, to: dst)
        let plist = dst.appendingPathComponent("Contents/Info.plist")
        let dict = NSDictionary(contentsOf: plist) as? [String: Any]
        if (dict?["CFBundleIdentifier"] as? String) != "local.shoubian.app" {
            throw UpdateError.badApp
        }
        // 真正卸载前等一小会儿，避免文件还占着挂载卷
        _ = await run("/usr/bin/hdiutil", ["detach", mp.path, "-quiet"])
        return dst
    }

    /// 把暂存的新 app 放到同目录，然后退出当前进程，由 shell 等退出后替换并重新打开。
    static func installAndRelaunch(stagedApp: URL, targetApp: String) throws {
        let fm = FileManager.default
        let target = URL(fileURLWithPath: targetApp)
        let parent = target.deletingLastPathComponent()
        guard fm.isWritableFile(atPath: parent.path) else { throw UpdateError.notWritable }
        let stageDir = parent.appendingPathComponent(".shoubian-update-\(UUID().uuidString.prefix(8))")
        try fm.createDirectory(at: stageDir, withIntermediateDirectories: true)
        let stagedNew = stageDir.appendingPathComponent(target.lastPathComponent)
        try fm.moveItem(at: stagedApp, to: stagedNew)
        let script = """
        sleep 0.6
        # 等待旧进程退出；如果被弹窗/保存提示卡住，最多等 4 秒后主动结束它，避免新旧两个手边同时运行
        i=0
        while kill -0 "$OLDPID" 2>/dev/null && [ "$i" -lt 20 ]; do
          i=$((i+1))
          sleep 0.2
        done
        if kill -0 "$OLDPID" 2>/dev/null; then
          kill "$OLDPID" 2>/dev/null || true
          sleep 0.4
        fi
        if kill -0 "$OLDPID" 2>/dev/null; then
          kill -9 "$OLDPID" 2>/dev/null || true
          sleep 0.2
        fi
        rm -rf "$TARGET"
        mv "$STAGED" "$TARGET"
        xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true
        rmdir "$(dirname "$STAGED")" 2>/dev/null || true
        /usr/bin/open -n "$TARGET"
        """
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", script]
        var env = ProcessInfo.processInfo.environment
        env["TARGET"] = target.path
        env["STAGED"] = stagedNew.path
        env["OLDPID"] = String(ProcessInfo.processInfo.processIdentifier)
        p.environment = env
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
    }
}

final class UpdateDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destination: URL
    private let onProgress: (Double) -> Void
    private var continuation: CheckedContinuation<Void, Error>?
    private var session: URLSession?

    init(destination: URL, onProgress: @escaping (Double) -> Void) {
        self.destination = destination
        self.onProgress = onProgress
        super.init()
    }

    func start(url: URL) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            self.continuation = cont
            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForResource = 1800
            cfg.timeoutIntervalForRequest = 20
            let s = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
            self.session = s
            var req = URLRequest(url: url)
            req.setValue("Shoubian-\(UpdateEngine.currentVersion)", forHTTPHeaderField: "User-Agent")
            s.downloadTask(with: req).resume()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesExpectedToWrite > 0 {
            let p = min(1.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
            onProgress(p)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let http = downloadTask.response as? HTTPURLResponse, http.statusCode >= 400 {
            finish(.failure(UpdateError.download("HTTP \(http.statusCode)")))
            return
        }
        do {
            let fm = FileManager.default
            try? fm.removeItem(at: destination)
            try fm.moveItem(at: location, to: destination)
            finish(.success(()))
        } catch {
            finish(.failure(UpdateError.download(error.localizedDescription)))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            finish(.failure(UpdateError.network(error.localizedDescription)))
        }
    }

    private func finish(_ result: Result<Void, Error>) {
        guard let cont = continuation else { return }
        continuation = nil
        session?.finishTasksAndInvalidate()
        session = nil
        cont.resume(with: result)
    }
}

@MainActor
final class UpdateStore: ObservableObject {
    static let autoKey = "shoubian.autoUpdate"
    static let lastCheckKey = "shoubian.update.lastCheck"

    @Published var checking = false
    @Published var available: UpdateInfo?
    @Published var statusMessage = ""
    @Published var errorMessage = ""
    @Published var promptVisible = false
    @Published var downloading = false
    @Published var progress: Double = 0
    @Published var autoCheck: Bool {
        didSet { UserDefaults.standard.set(autoCheck, forKey: Self.autoKey) }
    }

    init() {
        if UserDefaults.standard.object(forKey: Self.autoKey) == nil {
            autoCheck = true
        } else {
            autoCheck = UserDefaults.standard.bool(forKey: Self.autoKey)
        }
    }

    var currentVersion: String { UpdateEngine.currentVersion }

    /// 启动后自动检查：24 小时内只查一次。
    func autoCheckIfNeeded() {
        guard autoCheck, available == nil, !checking, !downloading else { return }
        if ProcessInfo.processInfo.environment["SHOUBIAN_NO_UPDATE_CHECK"] == "1" { return }
        let last = UserDefaults.standard.double(forKey: Self.lastCheckKey)
        let now = Date().timeIntervalSince1970
        // 每次启动都检查（只防 30 秒内的重复检查）；有新版本会弹窗提示
        if last > 0 && now - last < 30 { return }
        check(manual: false)
    }

    func check(manual: Bool = true) {
        guard !checking, !downloading else { return }
        checking = true
        errorMessage = ""
        if manual { statusMessage = "" }
        let feed = UpdateEngine.feedURL
        let cur = currentVersion
        let isManual = manual
        Task.detached(priority: .utility) { [weak self] in
            do {
                let info = try await UpdateEngine.fetchLatest(feed: feed)
                await MainActor.run {
                    guard let self else { return }
                    self.checking = false
                    UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastCheckKey)
                    if UpdateEngine.isNewer(info.version, than: cur) {
                        self.available = info
                        self.statusMessage = ""
                        if !isManual { self.promptVisible = true }
                    } else {
                        self.available = nil
                        self.promptVisible = false
                        self.statusMessage = LF("已是最新版本（v%@）", cur)
                    }
                }
            } catch {
                await MainActor.run {
                    guard let self else { return }
                    self.checking = false
                    self.errorMessage = LF("检查更新失败：%@", error.localizedDescription)
                }
            }
        }
    }

    /// 在浏览器中用国内镜像打开最新 DMG 下载；不使用 GitHub 直连。
    func openMirrorDownload() {
        if let info = available, let u = UpdateEngine.mirrorURLs(for: info.assetURL).first {
            NSWorkspace.shared.open(u)
            return
        }
        errorMessage = ""
        Task { [weak self] in
            do {
                let info = try await UpdateEngine.fetchLatest(feed: UpdateEngine.feedURL)
                guard let u = UpdateEngine.mirrorURLs(for: info.assetURL).first else {
                    throw UpdateError.download(L("没有可用的镜像下载地址"))
                }
                NSWorkspace.shared.open(u)
            } catch {
                self?.errorMessage = LF("检查更新失败：%@", error.localizedDescription)
            }
        }
    }

    func installAvailable() {
        guard let info = available, !downloading else { return }
        downloading = true
        progress = 0
        errorMessage = ""
        let workDir = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-update-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let dmg = workDir.appendingPathComponent(info.assetName)
                try await UpdateEngine.download(info, to: dmg) { p in
                    Task { @MainActor in self?.progress = p * 0.9 }
                }
                try UpdateEngine.verifySHA256(dmg, digest: info.digest)
                await MainActor.run { self?.progress = 0.92; self?.statusMessage = L("正在准备安装…") }
                let staged = try await UpdateEngine.stageApp(fromDMG: dmg, workDir: workDir)
                try UpdateEngine.installAndRelaunch(stagedApp: staged, targetApp: Bundle.main.bundlePath)
                await MainActor.run {
                    self?.progress = 1
                    self?.statusMessage = L("正在安装并重新打开手边…")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        NSApp.terminate(nil)
                        // 兜底：若退出被弹窗阻塞，1.5 秒后强制结束旧进程
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { exit(0) }
                    }
                }
            } catch {
                await MainActor.run {
                    self?.downloading = false
                    self?.progress = 0
                    self?.errorMessage = LF("更新失败：%@", error.localizedDescription)
                }
            }
        }
    }
}
