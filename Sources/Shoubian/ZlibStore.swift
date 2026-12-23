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

enum ZlibSearchType: String, CaseIterable, Identifiable {
    case book, article
    var id: String { rawValue }
    var title: String {
        switch self {
        case .book: return L("书籍")
        case .article: return L("文章")
        }
    }
}

enum ZlibFormat: String, CaseIterable, Identifiable {
    case epub, pdf, mobi, azw3, azw, txt, djvu, djv, fb2, rtf, lit
    var id: String { rawValue }
    var title: String { rawValue.uppercased() }
}

enum ZlibLanguage: String, CaseIterable, Identifiable {
    case chinese, english, japanese, korean, french, german, spanish, russian
    case italian, portuguese, arabic, dutch, polish, turkish, hindi
    var id: String { rawValue }
    var title: String {
        switch self {
        case .chinese: return L("中文")
        case .english: return L("英文")
        case .japanese: return L("日文")
        case .korean: return L("韩文")
        case .french: return L("法文")
        case .german: return L("德文")
        case .spanish: return L("西班牙文")
        case .russian: return L("俄文")
        case .italian: return L("意大利文")
        case .portuguese: return L("葡萄牙文")
        case .arabic: return L("阿拉伯文")
        case .dutch: return L("荷兰文")
        case .polish: return L("波兰文")
        case .turkish: return L("土耳其文")
        case .hindi: return L("印地文")
        }
    }
}

enum ZlibSort: String, CaseIterable, Identifiable {
    case defaultOrder = ""
    case popular, bestmatch, date, titleA, title, year, filesize, filesizeA
    var id: String { rawValue }
    var title: String {
        switch self {
        case .defaultOrder: return L("默认排序")
        case .popular: return L("最热门")
        case .bestmatch: return L("最佳匹配")
        case .date: return L("最近添加")
        case .titleA: return L("标题 A–Z")
        case .title: return L("标题 Z–A")
        case .year: return L("年份")
        case .filesize: return L("文件最大")
        case .filesizeA: return L("文件最小")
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
    @Published var searchType: ZlibSearchType = .book
    @Published var formats: Set<ZlibFormat> = []
    @Published var languages: Set<ZlibLanguage> = []
    @Published var fromYear = ""
    @Published var toYear = ""
    @Published var exactMatch = false
    @Published var sort: ZlibSort = .defaultOrder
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
    private var autoSearchTask: Task<Void, Never>?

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

    /// Demo state for screenshots and QA: runs a real search with several active filters.
    func loadDemo() {
        query = "dune"
        searchType = .book
        formats = [.epub]
        languages = [.english]
        fromYear = "2000"
        toYear = "2025"
        exactMatch = false
        sort = .popular
        Task { await search() }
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
        resetFilters()
        await loadDomains()
    }

    // MARK: search

    var activeFilterCount: Int {
        var n = 0
        if searchType == .article { n += 1 }
        if searchType == .book && !formats.isEmpty { n += 1 }
        if !languages.isEmpty { n += 1 }
        if !fromYear.trimmingCharacters(in: .whitespaces).isEmpty || !toYear.trimmingCharacters(in: .whitespaces).isEmpty { n += 1 }
        if exactMatch { n += 1 }
        if sort != .defaultOrder { n += 1 }
        return n
    }

    var formatsLabel: String {
        formats.isEmpty ? L("全部格式") : ZlibFormat.allCases.filter { formats.contains($0) }.map(\.title).joined(separator: "、")
    }

    var languagesLabel: String {
        languages.isEmpty ? L("全部语言") : ZlibLanguage.allCases.filter { languages.contains($0) }.map(\.title).joined(separator: "、")
    }

    var yearLabel: String {
        let f = fromYear.trimmingCharacters(in: .whitespaces)
        let t = toYear.trimmingCharacters(in: .whitespaces)
        if f.isEmpty && t.isEmpty { return L("不限年份") }
        if t.isEmpty { return LF("%@ 年及以后", f) }
        if f.isEmpty { return LF("%@ 年及以前", t) }
        return "\(f)–\(t)"
    }

    var searchPlaceholder: String {
        searchType == .article ? L("输入标题、作者或 DOI") : L("输入书名、作者或 ISBN")
    }

    func toggleFormat(_ f: ZlibFormat) {
        if formats.contains(f) { formats.remove(f) } else { formats.insert(f) }
        scheduleSearch()
    }

    func toggleLanguage(_ l: ZlibLanguage) {
        if languages.contains(l) { languages.remove(l) } else { languages.insert(l) }
        scheduleSearch()
    }

    func resetFilters() {
        searchType = .book
        formats = []
        languages = []
        fromYear = ""
        toYear = ""
        exactMatch = false
        sort = .defaultOrder
        errorMessage = nil
    }

    /// Debounced auto-search after filter controls change; year fields wait for Return / 搜索.
    func scheduleSearch() {
        autoSearchTask?.cancel()
        guard hasSearched else { return }
        autoSearchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            guard let self else { return }
            await self.search(reset: true)
        }
    }

    private func yearValidationError() -> String? {
        let f = fromYear.trimmingCharacters(in: .whitespaces)
        let t = toYear.trimmingCharacters(in: .whitespaces)
        var fv: Int?
        var tv: Int?
        if !f.isEmpty {
            guard f.count == 4, let v = Int(f), (1000...9999).contains(v) else {
                return L("起始年份格式有误，请输入 1000–9999 的四位年份")
            }
            fv = v
        }
        if !t.isEmpty {
            guard t.count == 4, let v = Int(t), (1000...9999).contains(v) else {
                return L("截止年份格式有误，请输入 1000–9999 的四位年份")
            }
            tv = v
        }
        if let fv, let tv, fv > tv {
            return L("起始年份不能晚于截止年份")
        }
        return nil
    }

    private func makeSearchArgs(query q: String, page target: Int) -> [String] {
        var args = ["search", q, "--json", "--count", "20", "--page", String(target)]
        if searchType == .article {
            args += ["--type", "article"]
        } else {
            for f in ZlibFormat.allCases where formats.contains(f) {
                args += ["--ext", f.rawValue]
            }
        }
        for l in ZlibLanguage.allCases where languages.contains(l) {
            args += ["--language", l.rawValue]
        }
        let f = fromYear.trimmingCharacters(in: .whitespaces)
        let t = toYear.trimmingCharacters(in: .whitespaces)
        if let v = Int(f), !f.isEmpty { args += ["--from-year", String(v)] }
        if let v = Int(t), !t.isEmpty { args += ["--to-year", String(v)] }
        if exactMatch { args.append("--exact") }
        if !sort.rawValue.isEmpty { args += ["--order", sort.rawValue] }
        return args
    }

    func search(reset: Bool = true) async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { errorMessage = L("请输入书名、作者或 ISBN"); return }
        if let bad = yearValidationError() {
            errorMessage = bad
            return
        }
        guard profile != nil else { needsLogin = true; return }
        await performSearch(query: q, target: reset ? 1 : page + 1, reset: reset)
    }

    private func performSearch(query q: String, target: Int, reset: Bool) async {
        let args = makeSearchArgs(query: q, page: target)
        isSearching = true
        errorMessage = nil
        hasSearched = true
        if reset { results = [] }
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
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, profile != nil else { return }
        if let bad = yearValidationError() { errorMessage = bad; return }
        await performSearch(query: q, target: page - 1, reset: false)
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
