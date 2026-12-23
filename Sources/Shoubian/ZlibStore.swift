import Foundation
import AppKit
import Combine

struct ZlibBook: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var authors: [String]?
    var publisher: String?
    var year: String?
    var language: String?
    var size: String?
    var cover: String?
    var url: String?
    var description: String?
    var fileExtension: String?

    enum CodingKeys: String, CodingKey {
        case id, name, authors, publisher, year, language, size, cover, url, description
        case fileExtension = "extension"
    }

    var authorsText: String { (authors ?? []).isEmpty ? "—" : (authors ?? []).joined(separator: ", ") }

    var metaText: String {
        [authorsText, year, publisher]
            .compactMap { $0 }
            .filter { !$0.isEmpty && $0 != "—" }
            .joined(separator: " · ")
    }

    var extText: String {
        let ext = (fileExtension ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return ext.isEmpty ? "" : ext.uppercased()
    }
}

struct ZlibSearchResponse: Codable {
    var books: [ZlibBook]
    var page: Int?
    var total_pages: Int?
}

struct ZlibDownloadResult: Codable {
    var id: String?
    var name: String?
    var path: String?
    var size: Int64?
}

struct ZlibProfile: Codable {
    var name: String?
    var email: String?
    var premium: Bool?
    var quota_known: Bool?
    var daily_remaining: Int?
    var daily_allowed: Int?
    var daily_amount: Int?
    var kindle_email: String?

    var quotaText: String {
        guard quota_known == true else { return L("额度暂不可用") }
        return LF("今日剩余 %@ / %@", String(daily_remaining ?? 0), String(daily_allowed ?? daily_amount ?? 0))
    }
}

struct ZlibDomain: Identifiable, Equatable {
    var id: String { name }
    var name: String
    var status: String
    var healthy: Bool { status == "healthy" }
}

enum ZlibFilter: String, CaseIterable, Identifiable {
    case all, epub, pdf, mobi
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return L("全部格式")
        case .epub: return "EPUB"
        case .pdf: return "PDF"
        case .mobi: return "MOBI"
        }
    }
}

struct ZlibRunResult: Sendable {
    var status: Int32
    var out: String
    var err: String
    var combined: String {
        let a = out.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = err.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        return a + "\n" + b
    }
}

@MainActor
final class ZlibStore: ObservableObject {
    @Published var query = ""
    @Published var filter: ZlibFilter = .all
    @Published var results: [ZlibBook] = []
    @Published var page = 1
    @Published var totalPages = 1
    @Published var totalLabel = ""

    @Published var isSearching = false
    @Published var hasSearched = false
    @Published var errorMessage: String?

    @Published var profile: ZlibProfile?
    @Published var needsLogin = false
    @Published var isCheckingSession = true
    @Published var binaryMissing = false

    @Published var loginDomain = ""
    @Published var loginEmail = ""
    @Published var loginPassword = ""
    @Published var domains: [ZlibDomain] = []
    @Published var isLoadingDomains = false
    @Published var isLoggingIn = false
    @Published var loginError: String?

    @Published var downloadingID: String?
    @Published var downloadProgressText = ""
    @Published var downloadError: String?
    @Published var lastDownloadedPath: String?
    @Published var lastDownloadedName: String?
    @Published var downloadDirPath: String

    private var started = false

    init() {
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads")
        downloadDirPath = downloads.appendingPathComponent("电子书", isDirectory: true).path
    }

    // MARK: binary

    nonisolated static func binaryPath() -> String? {
        var candidates: [String] = []
        if let res = Bundle.main.resourceURL {
            candidates.append(res.appendingPathComponent("bin/zlib").path)
        }
        candidates.append(contentsOf: ["/opt/homebrew/bin/zlib", "/usr/local/bin/zlib"])
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Run the bundled zlib CLI without a shell. stdout/stderr are captured separately.
    nonisolated static func run(_ args: [String], timeout: TimeInterval = 90, onErrLine: (@Sendable (String) -> Void)? = nil) async -> ZlibRunResult {
        guard let path = binaryPath() else {
            return ZlibRunResult(status: -1, out: "", err: "zlib binary not found")
        }
        return await withCheckedContinuation { (cont: CheckedContinuation<ZlibRunResult, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: path)
                p.arguments = args
                let outPipe = Pipe()
                let errPipe = Pipe()
                p.standardOutput = outPipe
                p.standardError = errPipe
                p.standardInput = FileHandle.nullDevice
                var env = ProcessInfo.processInfo.environment
                env["NO_COLOR"] = "1"
                env["TERM"] = "dumb"
                p.environment = env

                let box = ZlibRunBox()
                do {
                    try p.run()
                } catch {
                    cont.resume(returning: ZlibRunResult(status: -1, out: "", err: error.localizedDescription))
                    return
                }

                // Drain stdout and stderr concurrently so large JSON output cannot deadlock.
                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global(qos: .utility).async {
                    let d = outPipe.fileHandleForReading.readDataToEndOfFile()
                    box.lock.lock(); box.out = d; box.lock.unlock()
                    group.leave()
                }
                group.enter()
                DispatchQueue.global(qos: .utility).async {
                    let h = errPipe.fileHandleForReading
                    while true {
                        let d = h.availableData
                        if d.isEmpty { break }
                        if let line = String(data: d, encoding: .utf8) {
                            box.lock.lock(); box.err += line; box.lock.unlock()
                            if let cb = onErrLine { cb(line) }
                        }
                    }
                    group.leave()
                }

                let timer = DispatchWorkItem {
                    if p.isRunning { p.terminate() }
                }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: timer)
                p.waitUntilExit()
                timer.cancel()
                group.wait()
                box.lock.lock()
                let outData = box.out
                let errText = box.err
                box.lock.unlock()
                let outText = String(data: outData, encoding: .utf8) ?? ""
                cont.resume(returning: ZlibRunResult(status: p.terminationStatus, out: outText, err: errText))
            }
        }
    }

    // MARK: lifecycle

    func start() {
        guard !started else { return }
        started = true
        guard Self.binaryPath() != nil else {
            binaryMissing = true
            isCheckingSession = false
            return
        }
        Task {
            await refreshProfile()
            if needsLogin { await loadDomains() }
        }
    }

    func refreshProfile() async {
        isCheckingSession = true
        let res = await Self.run(["profile", "--json"], timeout: 45)
        isCheckingSession = false
        if res.status == 0, let data = res.out.data(using: .utf8),
           let p = try? JSONDecoder().decode(ZlibProfile.self, from: data) {
            profile = p
            needsLogin = false
            loginError = nil
        } else {
            profile = nil
            needsLogin = true
            if !Self.isNotLoggedIn(res.combined) && !res.combined.isEmpty {
                loginError = Self.cleanError(res.combined)
            }
        }
    }

    func loadDomains() async {
        guard !isLoadingDomains else { return }
        isLoadingDomains = true
        defer { isLoadingDomains = false }
        let res = await Self.run(["doctor", "--json"], timeout: 60)
        guard let data = res.out.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
        let list = arr.compactMap { obj -> ZlibDomain? in
            guard let d = obj["domain"] as? String else { return nil }
            return ZlibDomain(name: d, status: (obj["status"] as? String) ?? "")
        }
        domains = list
        if loginDomain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let first = list.first(where: { $0.healthy }) ?? list.first {
            loginDomain = first.name
        }
    }

    func login() async {
        guard !isLoggingIn else { return }
        let domain = loginDomain.trimmingCharacters(in: .whitespacesAndNewlines)
        let email = loginEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !domain.isEmpty, !email.isEmpty, !loginPassword.isEmpty else {
            loginError = L("请填写登录域名、邮箱和密码")
            return
        }
        isLoggingIn = true
        loginError = nil
        let res = await Self.run(["login", "--domain", domain, "--email", email, "--password", loginPassword], timeout: 90)
        isLoggingIn = false
        if res.status == 0, !Self.cleanError(res.combined).lowercased().contains("error") {
            loginPassword = ""
            await refreshProfile()
            if profile != nil {
                needsLogin = false
                return
            }
        }
        loginError = Self.cleanError(res.combined)
        if loginError?.isEmpty ?? true { loginError = L("登录失败，请检查域名、邮箱和密码") }
    }

    func logout() async {
        _ = await Self.run(["logout"], timeout: 20)
        profile = nil
        needsLogin = true
        results = []
        hasSearched = false
        totalLabel = ""
        page = 1
        totalPages = 1
        lastDownloadedPath = nil
        lastDownloadedName = nil
        errorMessage = nil
        await loadDomains()
    }

    // MARK: search

    func search(reset: Bool = true) async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { errorMessage = L("请输入书名、作者或 ISBN"); return }
        guard profile != nil else { needsLogin = true; return }
        let target = reset ? 1 : page + 1
        isSearching = true
        errorMessage = nil
        hasSearched = true
        if reset { results = [] }
        var args = ["search", q, "--json", "--count", "20", "--page", String(target)]
        if filter != .all { args += ["--ext", filter.rawValue] }
        let res = await Self.run(args, timeout: 90)
        isSearching = false
        if res.status == 0, let data = res.out.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(ZlibSearchResponse.self, from: data) {
            results = decoded.books
            page = decoded.page ?? target
            totalPages = max(1, decoded.total_pages ?? 1)
            totalLabel = LF("第 %@ / %@ 页 · 共 %@ 条", String(page), String(totalPages), String(results.count))
        } else {
            if Self.isNotLoggedIn(res.combined) {
                needsLogin = true
                profile = nil
            } else {
                errorMessage = Self.cleanError(res.combined)
                if errorMessage?.isEmpty ?? true { errorMessage = L("搜索失败，请稍后重试") }
            }
        }
    }

    func nextPage() async {
        guard page < totalPages, !isSearching else { return }
        await search(reset: false)
    }

    func previousPage() async {
        guard page > 1, !isSearching else { return }
        page -= 1
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, profile != nil else { return }
        isSearching = true
        errorMessage = nil
        var args = ["search", q, "--json", "--count", "20", "--page", String(page)]
        if filter != .all { args += ["--ext", filter.rawValue] }
        let res = await Self.run(args, timeout: 90)
        isSearching = false
        if res.status == 0, let data = res.out.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(ZlibSearchResponse.self, from: data) {
            results = decoded.books
            totalPages = max(1, decoded.total_pages ?? 1)
            totalLabel = LF("第 %@ / %@ 页 · 共 %@ 条", String(page), String(totalPages), String(results.count))
        } else {
            errorMessage = Self.cleanError(res.combined)
        }
    }

    // MARK: download

    func chooseDownloadDir() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = URL(fileURLWithPath: downloadDirPath)
        panel.prompt = L("选择文件夹")
        if panel.runModal() == .OK, let u = panel.url {
            downloadDirPath = u.path
        }
    }

    func download(_ book: ZlibBook) async {
        guard downloadingID == nil else { return }
        guard profile != nil else { needsLogin = true; return }
        let dir = URL(fileURLWithPath: downloadDirPath, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            downloadError = LF("无法创建下载文件夹：%@", error.localizedDescription)
            return
        }
        downloadingID = book.id
        downloadProgressText = "0%"
        downloadError = nil
        lastDownloadedPath = nil
        lastDownloadedName = nil
        let res = await Self.run(["download", book.id, "--dir", dir.path, "--json"], timeout: 600) { line in
            let pct = Self.percent(from: line)
            if !pct.isEmpty {
                Task { @MainActor [weak self] in
                    guard let self, self.downloadingID == book.id else { return }
                    self.downloadProgressText = pct
                }
            }
        }
        downloadingID = nil
        downloadProgressText = ""
        if res.status == 0 {
            let trimmed = res.out.trimmingCharacters(in: .whitespacesAndNewlines)
            if let data = trimmed.data(using: .utf8),
               let decoded = try? JSONDecoder().decode(ZlibDownloadResult.self, from: data) {
                lastDownloadedPath = decoded.path
                lastDownloadedName = decoded.name ?? book.name
                return
            }
            // Some failures can surface as plain text even with exit 0.
            if trimmed.lowercased().contains("error") {
                downloadError = Self.cleanError(res.combined)
                return
            }
            let fallback = dir.appendingPathComponent(book.name).path
            lastDownloadedPath = fallback
            lastDownloadedName = book.name
            return
        }
        downloadError = Self.cleanError(res.combined)
        if downloadError?.isEmpty ?? true { downloadError = L("下载失败，请检查网络或账号额度后重试") }
    }

    // MARK: helpers

    nonisolated static func percent(from text: String) -> String {
        guard let r = text.range(of: #"\d{1,3}%"#, options: .regularExpression) else { return "" }
        return String(text[r])
    }

    nonisolated static func isNotLoggedIn(_ text: String) -> Bool {
        text.lowercased().contains("not logged in") || text.contains("未登录")
    }

    nonisolated static func cleanError(_ text: String) -> String {
        var t = text
        // Strip ANSI escape sequences if the CLI emitted any.
        t = t.replacingOccurrences(of: #"\u{001B}\[[0-9;]*[A-Za-z]"#, with: "", options: .regularExpression)
        let lines = t.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var picked = lines.first(where: { $0.lowercased().contains("error") || $0.contains("✗") }) ?? lines.last ?? ""
        picked = picked.trimmingCharacters(in: CharacterSet(charactersIn: "✗ "))
        if picked.lowercased().hasPrefix("error:") { picked = String(picked.dropFirst(6)).trimmingCharacters(in: .whitespaces) }
        if picked.count > 260 { picked = String(picked.prefix(260)) + "…" }
        return picked
    }

    func abbreviate(_ path: String) -> String {
        (path as NSString).abbreviatingWithTildeInPath
    }
}

private final class ZlibRunBox: @unchecked Sendable {
    let lock = NSLock()
    var out = Data()
    var err = ""
}
