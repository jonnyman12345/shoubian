import SwiftUI
import AppKit
import Foundation

// MARK: - Models

enum ArchiveMode: String, CaseIterable, Identifiable {
    case compress = "压缩文件"
    case extract = "解压文件"
    var id: String { rawValue }
}

enum ArchiveCreateFormat: String, CaseIterable, Identifiable {
    case zip = "ZIP"
    case sevenZip = "7Z"
    case tar = "TAR"
    case tarGz = "TAR.GZ"
    case tarBz2 = "TAR.BZ2"
    case tarXz = "TAR.XZ"

    var id: String { rawValue }

    var ext: String {
        switch self {
        case .zip: return "zip"
        case .sevenZip: return "7z"
        case .tar: return "tar"
        case .tarGz: return "tar.gz"
        case .tarBz2: return "tar.bz2"
        case .tarXz: return "tar.xz"
        }
    }

    var note: String {
        switch self {
        case .zip: return "兼容性最好，Windows / macOS 均可直接打开"
        case .sevenZip: return "压缩率更高，用 7-Zip / Keka 等可打开"
        case .tar: return "仅打包不压缩（Unix 标准格式）"
        case .tarGz: return "tar + gzip，Unix / Linux 最常用"
        case .tarBz2: return "tar + bzip2，压缩率略高"
        case .tarXz: return "tar + xz，压缩率最高，耗时略长"
        }
    }
}

struct ArchiveItem: Identifiable {
    let id = UUID()
    let url: URL
    let name: String
    let isDirectory: Bool
    let size: Int64
}

struct ArchiveEntry: Identifiable, Hashable {
    let id = UUID()
    let path: String
    let size: Int64
    let isDir: Bool
}

// MARK: - Engine (bundled 7-Zip 7zz + system tar)

enum ArchiveEngine {
    struct RunResult {
        let code: Int32
        let output: String
    }

    static let tarURL = URL(fileURLWithPath: "/usr/bin/tar")

    static var bundled7zz: URL? {
        if let res = Bundle.main.resourceURL {
            let p = res.appendingPathComponent("bin/7zz")
            if FileManager.default.isExecutableFile(atPath: p.path) { return p }
        }
        for p in ["/opt/homebrew/bin/7zz", "/usr/local/bin/7zz", "/opt/homebrew/bin/7z", "/usr/local/bin/7z"] {
            if FileManager.default.isExecutableFile(atPath: p) { return URL(fileURLWithPath: p) }
        }
        return nil
    }

    static func run(_ executable: URL, _ args: [String], cwd: URL? = nil) -> RunResult {
        let p = Process()
        p.executableURL = executable
        p.arguments = args
        if let cwd { p.currentDirectoryURL = cwd }
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        do {
            try p.run()
        } catch {
            return RunResult(code: -1, output: LF("无法启动 %@：%@", executable.lastPathComponent, error.localizedDescription))
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return RunResult(code: p.terminationStatus, output: String(data: data, encoding: .utf8) ?? "")
    }

    static func parseListing(_ text: String) -> (entries: [ArchiveEntry], encrypted: Bool) {
        var entries: [ArchiveEntry] = []
        var path: String?
        var size: Int64 = 0
        var isDir = false
        var encrypted = false
        func flush() {
            if let p = path, !p.isEmpty {
                entries.append(ArchiveEntry(path: p, size: size, isDir: isDir))
            }
            path = nil
            size = 0
            isDir = false
        }
        for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                flush()
                continue
            }
            if line.hasPrefix("Path = ") {
                path = String(line.dropFirst("Path = ".count))
            } else if line.hasPrefix("Size = ") {
                let v = line.dropFirst("Size = ".count).trimmingCharacters(in: .whitespaces)
                size = Int64(v) ?? 0
            } else if line.hasPrefix("Attributes = ") {
                let a = String(line.dropFirst("Attributes = ".count))
                isDir = a.hasPrefix("D")
            } else if line.hasPrefix("Folder = ") {
                if line == "Folder = +" { isDir = true }
            } else if line.hasPrefix("Encrypted = ") {
                if line == "Encrypted = +" { encrypted = true }
            }
        }
        flush()
        return (entries, encrypted)
    }

    static func isTarFamily(_ url: URL) -> Bool {
        let lower = url.lastPathComponent.lowercased()
        for suf in [".tar", ".tar.gz", ".tgz", ".tar.bz2", ".tbz2", ".tbz", ".tar.xz", ".txz"] {
            if lower.hasSuffix(suf) { return true }
        }
        return false
    }

    static func list(archive: URL) -> (entries: [ArchiveEntry], encrypted: Bool, error: String?) {
        // tar / tar.gz / tar.bz2 / tar.xz：bsdtar 一次读取（7zz 只解外层 gz，需两段解压）
        if isTarFamily(archive) {
            let r = run(tarURL, ["-tf", archive.path])
            if r.code == 0 {
                let entries = r.output.split(separator: "\n").map { line -> ArchiveEntry in
                    let s = String(line)
                    let isDir = s.hasSuffix("/")
                    return ArchiveEntry(path: isDir ? String(s.dropLast()) : s, size: 0, isDir: isDir)
                }
                return (entries, false, nil)
            }
            return ([], false, friendlyError(r.output, fallback: L("无法读取压缩包内容")))
        }
        if let z = bundled7zz {
            let r = run(z, ["l", "-ba", "-slt", archive.path])
            if r.code == 0 || r.code == 1 {
                let parsed = parseListing(r.output)
                if !parsed.entries.isEmpty || r.code == 0 {
                    return (parsed.entries, parsed.encrypted, nil)
                }
            }
            return ([], false, friendlyError(r.output, fallback: L("无法读取压缩包内容")))
        }
        let r = run(tarURL, ["-tf", archive.path])
        if r.code == 0 {
            let entries = r.output.split(separator: "\n").map {
                ArchiveEntry(path: String($0), size: 0, isDir: String($0).hasSuffix("/"))
            }
            return (entries, false, nil)
        }
        return ([], false, friendlyError(r.output, fallback: L("无法读取压缩包内容")))
    }

    static func summaryError(_ output: String, fallback: String) -> String {
        let lines = output.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let tail = lines.suffix(2).joined(separator: " · ")
        return tail.isEmpty ? fallback : tail
    }

    static func friendlyError(_ output: String, fallback: String) -> String {
        let lower = output.lowercased()
        if lower.contains("wrong password") || lower.contains("enter password") || (lower.contains("password") && lower.contains("error")) {
            return L("密码错误，或该压缩包需要密码")
        }
        if lower.contains("can not open the file as archive") || lower.contains("is not archive") || lower.contains("unexpected end") || lower.contains("can't open as archive") {
            return L("无法识别的压缩包格式，或文件已损坏")
        }
        if lower.contains("no such file") || lower.contains("cannot find the file") {
            return L("文件不存在或已被移动")
        }
        return LF("%@：%@", fallback, summaryError(output, fallback: L("未知错误")))
    }
}

// MARK: - Store

@MainActor
final class ArchiveStore: ObservableObject {
    @Published var mode: ArchiveMode = .compress

    // 压缩
    @Published var items: [ArchiveItem] = []
    @Published var format: ArchiveCreateFormat = .zip {
        didSet { syncName() }
    }
    @Published var outputName = isEnglishUI ? "Archive.zip" : "归档.zip"
    @Published var outputDir: URL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads", isDirectory: true)

    // 解压
    @Published var archiveURL: URL?
    @Published var archiveEntries: [ArchiveEntry] = []
    @Published var archiveEncrypted = false
    @Published var archiveSize: Int64 = 0
    @Published var destination: URL?
    @Published var autoDestination: URL?
    @Published var password = ""

    // 共用
    @Published var isWorking = false
    @Published var isInspecting = false
    @Published var progressText = ""
    @Published var errorMessage: String?
    @Published var lastOutputURL: URL?
    @Published var lastOutputLabel = ""
    @Published var lastOutputDetail = ""
    @Published var revealAfter = true
    private var inspectSeq = 0

    // MARK: 压缩列表

    func addItems(_ urls: [URL]) {
        var existing = Set(items.map { $0.url.standardizedFileURL.path })
        for u in urls {
            let su = u.standardizedFileURL
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: su.path, isDirectory: &isDir) else { continue }
            if existing.contains(su.path) { continue }
            existing.insert(su.path)
            let size: Int64
            if isDir.boolValue {
                size = ArchiveStore.directorySize(su)
            } else {
                size = ((try? FileManager.default.attributesOfItem(atPath: su.path)[.size] as? NSNumber)?.int64Value) ?? 0
            }
            items.append(ArchiveItem(url: su, name: su.lastPathComponent, isDirectory: isDir.boolValue, size: size))
        }
    }

    func removeItem(_ id: UUID) {
        items.removeAll { $0.id == id }
    }

    func clearItems() {
        items = []
    }

    func totalBytes() -> Int64 {
        items.reduce(0) { $0 + $1.size }
    }

    static func directorySize(_ url: URL) -> Int64 {
        var total: Int64 = 0
        if let en = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) {
            for case let f as URL in en {
                if let v = try? f.resourceValues(forKeys: [.fileSizeKey]), let s = v.fileSize {
                    total += Int64(s)
                }
            }
        }
        return total
    }

    // MARK: 压缩

    func syncName() {
        let t = outputName.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || t.hasPrefix("归档") {
            outputName = "归档.\(format.ext)"
        }
    }

    func normalizedOutputName() -> String {
        var n = outputName.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { n = isEnglishUI ? "Archive" : "归档" }
        let suffix = "." + format.ext
        let lower = n.lowercased()
        if lower.hasSuffix(suffix) { return n }
        for known in ["tar.gz", "tar.bz2", "tar.xz", "zip", "7z", "tar", "rar", "gz", "bz2", "xz"] {
            if lower.hasSuffix("." + known) {
                let base = String(n.dropLast(known.count + 1))
                return (base.isEmpty ? (isEnglishUI ? "Archive" : "归档") : base) + suffix
            }
        }
        return n + suffix
    }

    func compress() {
        guard !items.isEmpty else {
            errorMessage = L("请先添加要压缩的文件或文件夹")
            return
        }
        guard !isWorking else { return }
        let fmt = format
        let urls = items.map { $0.url }
        let base = ArchiveStore.commonBase(for: urls)
        var rels: [String] = []
        for u in urls {
            if let r = ArchiveStore.relativePath(u, to: base) {
                rels.append(r)
            }
        }
        guard rels.count == urls.count, !rels.isEmpty else {
            errorMessage = L("无法计算相对路径，请把文件放在同一目录下再试")
            return
        }
        let name = normalizedOutputName()
        let out = ArchiveStore.uniqueURL(dir: outputDir, name: name)
        do {
            try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        } catch {
            errorMessage = LF("无法创建保存目录：%@", error.localizedDescription)
            return
        }
        let count = items.count
        isWorking = true
        isInspecting = false
        progressText = LF("正在压缩（%@ 项）…", String(count))
        errorMessage = nil
        lastOutputURL = nil
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res: ArchiveEngine.RunResult
            switch fmt {
            case .zip, .sevenZip:
                guard let z = ArchiveEngine.bundled7zz else {
                    DispatchQueue.main.async {
                        self?.isWorking = false
                        self?.errorMessage = L("缺少 7-Zip 组件（应用资源不完整）")
                    }
                    return
                }
                let type = fmt == .zip ? "-tzip" : "-t7z"
                res = ArchiveEngine.run(z, ["a", type, "-mx=5", "-bd", "-y", out.path] + rels, cwd: base)
            case .tar, .tarGz, .tarBz2, .tarXz:
                let flag: String
                switch fmt {
                case .tar: flag = "-cf"
                case .tarGz: flag = "-czf"
                case .tarBz2: flag = "-cjf"
                default: flag = "-cJf"
                }
                res = ArchiveEngine.run(ArchiveEngine.tarURL, [flag, out.path] + rels, cwd: base)
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isWorking = false
                if res.code == 0 || res.code == 1 {
                    self.lastOutputURL = out
                    self.lastOutputLabel = L("压缩完成")
                    self.lastOutputDetail = LF("%@ · %@ 项", fmt.rawValue, String(count))
                } else {
                    try? FileManager.default.removeItem(at: out)
                    self.errorMessage = ArchiveEngine.friendlyError(res.output, fallback: L("压缩失败"))
                }
            }
        }
    }

    // MARK: 解压

    func selectArchive(_ url: URL) {
        inspectSeq += 1
        let seq = inspectSeq
        archiveURL = url
        archiveEntries = []
        archiveEncrypted = false
        archiveSize = ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value) ?? 0
        destination = nil
        autoDestination = ArchiveStore.autoDestination(for: url)
        password = ""
        errorMessage = nil
        lastOutputURL = nil
        isInspecting = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let listed = ArchiveEngine.list(archive: url)
            DispatchQueue.main.async {
                guard let self, seq == self.inspectSeq else { return }
                self.isInspecting = false
                self.archiveEntries = listed.entries
                self.archiveEncrypted = listed.encrypted
                if let e = listed.error, listed.entries.isEmpty {
                    self.errorMessage = e
                }
            }
        }
    }

    func resolvedDestination() -> URL {
        if let d = destination { return d }
        if let a = autoDestination { return a }
        if let u = archiveURL {
            return ArchiveStore.autoDestination(for: u)
        }
        return outputDir
    }

    func extract() {
        guard let archive = archiveURL, !isWorking else {
            errorMessage = L("请先选择一个压缩包")
            return
        }
        if archiveEncrypted && password.isEmpty {
            errorMessage = L("该压缩包有密码保护，请在右侧输入密码")
            return
        }
        let dest = resolvedDestination()
        do {
            try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        } catch {
            errorMessage = LF("无法创建解压目录：%@", error.localizedDescription)
            return
        }
        let pw = password
        isWorking = true
        progressText = L("正在解压…")
        errorMessage = nil
        lastOutputURL = nil
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var res: ArchiveEngine.RunResult
            if ArchiveEngine.isTarFamily(archive) {
                res = ArchiveEngine.run(ArchiveEngine.tarURL, ["-xf", archive.path, "-C", dest.path])
            } else if let z = ArchiveEngine.bundled7zz {
                var args = ["x", "-y", "-bd", "-o\(dest.path)"]
                if !pw.isEmpty { args.append("-p\(pw)") }
                args.append(archive.path)
                res = ArchiveEngine.run(z, args)
            } else {
                res = ArchiveEngine.run(ArchiveEngine.tarURL, ["-xf", archive.path, "-C", dest.path])
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isWorking = false
                if res.code == 0 || res.code == 1 {
                    self.lastOutputURL = dest
                    self.lastOutputLabel = L("解压完成")
                    self.lastOutputDetail = archive.lastPathComponent
                } else {
                    self.errorMessage = ArchiveEngine.friendlyError(res.output, fallback: L("解压失败"))
                }
            }
        }
    }

    // MARK: 路径辅助

    static func splitArchiveSuffix(_ name: String) -> (base: String, ext: String) {
        let lower = name.lowercased()
        for suf in ["tar.gz", "tar.bz2", "tar.xz", "tar.zst"] {
            if lower.hasSuffix("." + suf) {
                return (String(name.dropLast(suf.count + 1)), suf)
            }
        }
        let ns = name as NSString
        let e = ns.pathExtension
        if e.isEmpty { return (name, "") }
        return (ns.deletingPathExtension, e)
    }

    static func stripArchiveExtension(_ name: String) -> String {
        let s = splitArchiveSuffix(name)
        return s.base.isEmpty ? name : s.base
    }

    static func autoDestination(for archive: URL) -> URL {
        let base = stripArchiveExtension(archive.lastPathComponent)
        let parent = archive.deletingLastPathComponent()
        var cand = parent.appendingPathComponent(base.isEmpty ? (isEnglishUI ? "Extracted" : "解压文件") : base, isDirectory: true)
        var i = 2
        while FileManager.default.fileExists(atPath: cand.path) {
            cand = parent.appendingPathComponent("\(base.isEmpty ? (isEnglishUI ? "Extracted" : "解压文件") : base) (\(i))", isDirectory: true)
            i += 1
        }
        return cand
    }

    static func uniqueURL(dir: URL, name: String) -> URL {
        let (base, ext) = splitArchiveSuffix(name)
        var cand = dir.appendingPathComponent(name)
        var i = 2
        while FileManager.default.fileExists(atPath: cand.path) {
            let n = ext.isEmpty ? "\(base) (\(i))" : "\(base) (\(i)).\(ext)"
            cand = dir.appendingPathComponent(n)
            i += 1
        }
        return cand
    }

    static func commonBase(for urls: [URL]) -> URL {
        let parents = urls.map { $0.standardizedFileURL.deletingLastPathComponent().pathComponents }
        guard var common = parents.first else { return URL(fileURLWithPath: NSHomeDirectory()) }
        for comps in parents.dropFirst() {
            var i = 0
            while i < min(common.count, comps.count) && common[i] == comps[i] { i += 1 }
            common = Array(common.prefix(i))
        }
        if common.isEmpty { return URL(fileURLWithPath: "/") }
        return URL(fileURLWithPath: NSString.path(withComponents: common))
    }

    static func relativePath(_ url: URL, to base: URL) -> String? {
        let b = base.standardizedFileURL.path
        let u = url.standardizedFileURL.path
        if b == "/" {
            return u.hasPrefix("/") ? String(u.dropFirst()) : u
        }
        let prefix = b + "/"
        guard u.hasPrefix(prefix) else { return nil }
        return String(u.dropFirst(prefix.count))
    }

    /// Local demo data for UI previews (`--archive-demo`).
    private func loadDemoEnglish() {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("shoubian-archive-demo-\(UUID().uuidString)")
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        let folder = root.appendingPathComponent("Project Files", isDirectory: true)
        try? fm.createDirectory(at: folder.appendingPathComponent("Drawings"), withIntermediateDirectories: true)
        try? "Shoubian archive demo file\n".write(to: folder.appendingPathComponent("Readme.txt"), atomically: true, encoding: .utf8)
        try? String(repeating: "demo drawing data\n", count: 60).write(to: folder.appendingPathComponent("Drawings/Floor Plan.txt"), atomically: true, encoding: .utf8)
        try? "Meeting notes demo content\n".write(to: root.appendingPathComponent("Meeting Notes.txt"), atomically: true, encoding: .utf8)
        mode = .compress
        addItems([folder, root.appendingPathComponent("Meeting Notes.txt")])
        outputName = "Archive.zip"
    }

    func loadDemo() {
        if isEnglishUI { loadDemoEnglish(); return }
        mode = .compress
        errorMessage = nil
        lastOutputURL = nil
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-archive-demo", isDirectory: true)
        try? FileManager.default.removeItem(at: root)
        let folder = root.appendingPathComponent("项目资料", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder.appendingPathComponent("图纸"), withIntermediateDirectories: true)
        try? "手边压缩解压演示文件\n".write(to: folder.appendingPathComponent("说明.txt"), atomically: true, encoding: .utf8)
        try? String(repeating: "demo drawing data\n", count: 60).write(to: folder.appendingPathComponent("图纸/平面图.txt"), atomically: true, encoding: .utf8)
        try? "会议纪要演示内容\n".write(to: root.appendingPathComponent("会议纪要.txt"), atomically: true, encoding: .utf8)
        clearItems()
        addItems([folder, root.appendingPathComponent("会议纪要.txt")])
        format = .zip
        outputName = "归档.zip"
    }

    /// Local demo archive for UI previews of the extract tab (`--archive-demo-extract`).
    func loadDemoExtract() {
        mode = .extract
        errorMessage = nil
        lastOutputURL = nil
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-archive-demo", isDirectory: true)
        let folder = root.appendingPathComponent("项目资料", isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path) {
            try? FileManager.default.createDirectory(at: folder.appendingPathComponent("图纸"), withIntermediateDirectories: true)
        }
        let zip = root.appendingPathComponent("项目资料.zip")
        if let z = ArchiveEngine.bundled7zz {
            try? FileManager.default.removeItem(at: zip)
            _ = ArchiveEngine.run(z, ["a", "-tzip", "-mx=5", "-y", zip.path, "项目资料"], cwd: root)
        }
        if FileManager.default.fileExists(atPath: zip.path) {
            selectArchive(zip)
        }
    }

    func formatLabel() -> String {
        guard let u = archiveURL else { return "—" }
        let lower = u.lastPathComponent.lowercased()
        for (suffix, label) in [(".tar.gz", "TAR.GZ"), (".tar.bz2", "TAR.BZ2"), (".tar.xz", "TAR.XZ"), (".tgz", "TAR.GZ"), (".tbz2", "TAR.BZ2"), (".txz", "TAR.XZ")] {
            if lower.hasSuffix(suffix) { return label }
        }
        let ext = u.pathExtension.uppercased()
        switch ext {
        case "ZIP", "Z01": return "ZIP"
        case "7Z": return "7Z"
        case "RAR": return "RAR"
        case "TAR": return "TAR"
        case "GZ": return "GZIP"
        case "BZ2", "BZ": return "BZIP2"
        case "XZ": return "XZ"
        case "ZST": return "ZSTD"
        case "ISO": return "ISO"
        case "DMG": return "DMG"
        case "CAB": return "CAB"
        case "WIM": return "WIM"
        case "XAR": return "XAR"
        default: return ext.isEmpty ? (isEnglishUI ? "Archive" : "归档") : ext
        }
    }
}
