import Foundation
import SwiftUI
import AppKit

enum OptimizeSafety: String, CaseIterable, Identifiable {
    case safe, review, manual
    var id: String { rawValue }
    var title: String {
        switch self {
        case .safe: return "安全"
        case .review: return "需确认"
        case .manual: return "锁定"
        }
    }
}

enum OptimizeAction: Equatable {
    case remove
    case trash
    case manual
}

struct OptimizeItem: Identifiable, Equatable {
    var id: String { path }
    var title: String
    var detail: String
    var path: String
    var size: Int64
    var safety: OptimizeSafety
    var category: String
    var command: String
    var action: OptimizeAction

    var selectable: Bool { safety != .manual && action != .manual }
    var displayPath: String { (path as NSString).abbreviatingWithTildeInPath }
}

struct OptimizeCleanupResult {
    var removedIDs: Set<String> = []
    var quarantinedBytes: Int64 = 0
    var quarantinedCount: Int = 0
    var errors: [String] = []
    var log: [String] = []
}

struct QuarantineItem: Codable, Identifiable, Equatable {
    var id: UUID
    var title: String
    var originalPath: String
    var storedName: String
    var category: String
    var size: Int64
    var createdAt: Date
    var expiresAt: Date

    var displayPath: String { (originalPath as NSString).abbreviatingWithTildeInPath }
    var storedURL: URL { SystemOptimizeStore.quarantineRoot.appendingPathComponent(id.uuidString).appendingPathComponent(storedName) }
}

enum OptimizeFilter: String, CaseIterable, Identifiable {
    case all, safe, review, manual
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "全部"
        case .safe: return "安全"
        case .review: return "需确认"
        case .manual: return "锁定"
        }
    }
}

@MainActor
final class SystemOptimizeStore: ObservableObject {
    @Published var items: [OptimizeItem] = []
    @Published var isScanning = false
    @Published var isCleaning = false
    @Published var selected: Set<String> = []
    @Published var lastScanDate: Date?
    @Published var searchText = ""
    @Published var filter: OptimizeFilter = .all
    @Published var statusText = ""
    @Published var errorMessage: String?
    @Published var pendingItems: [OptimizeItem] = []
    @Published var showConfirm = false
    @Published var showResult = false
    @Published var cleanupResult: OptimizeCleanupResult?
    @Published var quarantine: [QuarantineItem] = []
    @Published var quarantineRetentionHours: Int = 48
    @Published var quarantineMessage: String?
    @Published var showPurgeConfirm = false

    var selectedItems: [OptimizeItem] {
        items.filter { selected.contains($0.id) && $0.selectable }
    }

    var selectedBytes: Int64 {
        selectedItems.reduce(0) { $0 + $1.size }
    }

    var totalBytes: Int64 {
        items.reduce(0) { $0 + $1.size }
    }

    var safeBytes: Int64 {
        items.filter { $0.safety == .safe }.reduce(0) { $0 + $1.size }
    }

    var reviewBytes: Int64 {
        items.filter { $0.safety == .review }.reduce(0) { $0 + $1.size }
    }

    var lockedBytes: Int64 {
        items.filter { $0.safety == .manual }.reduce(0) { $0 + $1.size }
    }

    var quarantineBytes: Int64 {
        quarantine.reduce(0) { $0 + $1.size }
    }

    var quarantineRetentionLabel: String {
        switch quarantineRetentionHours {
        case 24: return L("24 小时")
        case 168: return L("7 天")
        case 720: return L("30 天")
        default: return L("48 小时")
        }
    }

    var filteredItems: [OptimizeItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return items.filter { item in
            let matchFilter: Bool
            switch filter {
            case .all: matchFilter = true
            case .safe: matchFilter = item.safety == .safe
            case .review: matchFilter = item.safety == .review
            case .manual: matchFilter = item.safety == .manual
            }
            if !matchFilter { return false }
            if q.isEmpty { return true }
            return item.title.lowercased().contains(q) || item.path.lowercased().contains(q) || item.category.lowercased().contains(q) || item.detail.lowercased().contains(q)
        }
    }

    var categories: [(name: String, items: [OptimizeItem])] {
        let order = ["开发缓存", "包管理器缓存", "创意缓存", "虚拟化与模型", "应用缓存", "日志", "应用数据"]
        let groups = Dictionary(grouping: filteredItems, by: { $0.category })
        return groups.keys.sorted { a, b in
            let ia = order.firstIndex(of: a) ?? 99
            let ib = order.firstIndex(of: b) ?? 99
            if ia != ib { return ia < ib }
            return a < b
        }.map { ($0, (groups[$0] ?? []).sorted { $0.size > $1.size }) }
    }

    init() {
        quarantineRetentionHours = UserDefaults.standard.integer(forKey: "shoubian.optimize.quarantineHours")
        if quarantineRetentionHours <= 0 { quarantineRetentionHours = 48 }
        loadQuarantine()
    }

    func scanIfNeeded() {
        if items.isEmpty && lastScanDate == nil && !isScanning {
            scan()
        }
    }

    func scan() {
        guard !isScanning, !isCleaning else { return }
        isScanning = true
        errorMessage = nil
        statusText = L("正在扫描系统数据与缓存…")
        selected.removeAll()
        let started = Date()
        Task {
            let found = await Task.detached(priority: .userInitiated) {
                SystemOptimizeStore.scanAll()
            }.value
            self.items = found
            self.lastScanDate = Date()
            self.isScanning = false
            self.statusText = LF("扫描完成 · 用时 %@ 秒", String(format: "%.1f", Date().timeIntervalSince(started)))
            if found.isEmpty {
                self.errorMessage = L("没有发现可清理的系统数据")
            }
        }
    }

    func toggle(_ item: OptimizeItem) {
        guard item.selectable else { return }
        if selected.contains(item.id) { selected.remove(item.id) } else { selected.insert(item.id) }
    }

    func selectAllSafe() {
        selected = Set(items.filter { $0.safety == .safe }.map { $0.id })
    }

    func clearSelection() {
        selected.removeAll()
    }

    func requestCleanup() {
        let chosen = selectedItems
        guard !chosen.isEmpty else {
            errorMessage = L("请先选择要清理的项目")
            return
        }
        pendingItems = chosen
        showConfirm = true
    }

    func performCleanup() {
        let chosen = pendingItems
        showConfirm = false
        guard !chosen.isEmpty, !isCleaning else { return }
        isCleaning = true
        statusText = L("正在移入隔离区…")
        errorMessage = nil
        let hours = quarantineRetentionHours
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                SystemOptimizeStore.quarantineItems(chosen, retentionHours: hours)
            }.value
            self.isCleaning = false
            self.cleanupResult = result
            self.items.removeAll { result.removedIDs.contains($0.id) }
            self.selected.subtract(result.removedIDs)
            self.pendingItems = []
            self.loadQuarantine()
            if let first = result.errors.first {
                self.errorMessage = first
            }
            self.statusText = LF("已移入隔离区 %@ 项 · %@（可恢复）", String(result.quarantinedCount), SystemFormat.storage(UInt64(max(0, result.quarantinedBytes))))
            self.showResult = true
        }
    }

    // MARK: - Quarantine

    nonisolated static var quarantineRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Shoubian/Quarantine", isDirectory: true)
    }

    private static var quarantineIndexURL: URL {
        quarantineRoot.appendingPathComponent("index.json")
    }

    private func loadQuarantine() {
        let fm = FileManager.default
        let root = Self.quarantineRoot
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        var list: [QuarantineItem] = []
        if let data = try? Data(contentsOf: Self.quarantineIndexURL),
           let decoded = try? JSONDecoder().decode([QuarantineItem].self, from: data) {
            list = decoded.filter { fm.fileExists(atPath: $0.storedURL.path) }
        }
        let now = Date()
        let expired = list.filter { $0.expiresAt <= now }
        for item in expired {
            try? fm.removeItem(at: root.appendingPathComponent(item.id.uuidString))
        }
        list.removeAll { $0.expiresAt <= now }
        quarantine = list
        if !expired.isEmpty { quarantineMessage = LF("已自动清理 %@ 个到期隔离项", String(expired.count)) }
        saveQuarantine()
    }

    private func saveQuarantine() {
        let fm = FileManager.default
        try? fm.createDirectory(at: Self.quarantineRoot, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(quarantine) {
            try? data.write(to: Self.quarantineIndexURL, options: .atomic)
        }
    }

    func setRetention(_ hours: Int) {
        quarantineRetentionHours = hours
        UserDefaults.standard.set(hours, forKey: "shoubian.optimize.quarantineHours")
        let newExpiry: (Date) -> Date = { created in
            created.addingTimeInterval(TimeInterval(hours) * 3600)
        }
        for i in quarantine.indices {
            quarantine[i].expiresAt = newExpiry(quarantine[i].createdAt)
        }
        let now = Date()
        let expired = quarantine.filter { $0.expiresAt <= now }
        for item in expired { try? FileManager.default.removeItem(at: Self.quarantineRoot.appendingPathComponent(item.id.uuidString)) }
        quarantine.removeAll { $0.expiresAt <= now }
        saveQuarantine()
    }

    func restore(_ item: QuarantineItem) {
        let fm = FileManager.default
        let stored = item.storedURL
        guard fm.fileExists(atPath: stored.path) else {
            quarantine.removeAll { $0.id == item.id }
            saveQuarantine()
            quarantineMessage = L("隔离文件已不存在")
            return
        }
        let original = URL(fileURLWithPath: item.originalPath)
        let parent = original.deletingLastPathComponent()
        do {
            try fm.createDirectory(at: parent, withIntermediateDirectories: true)
            if fm.fileExists(atPath: original.path) {
                quarantineMessage = LF("原位置已有同名文件，未覆盖：%@", item.displayPath)
                return
            }
            try fm.moveItem(at: stored, to: original)
            try? fm.removeItem(at: Self.quarantineRoot.appendingPathComponent(item.id.uuidString))
            quarantine.removeAll { $0.id == item.id }
            saveQuarantine()
            quarantineMessage = LF("已恢复 %@", item.title)
        } catch {
            quarantineMessage = LF("恢复失败：%@", error.localizedDescription)
        }
    }

    func restoreAll() {
        var failures = 0
        for item in quarantine {
            let before = quarantine.count
            restore(item)
            if quarantine.count == before { failures += 1 }
        }
        if failures == 0 { quarantineMessage = L("已恢复全部隔离项") }
    }

    func purge(_ item: QuarantineItem) {
        try? FileManager.default.removeItem(at: Self.quarantineRoot.appendingPathComponent(item.id.uuidString))
        quarantine.removeAll { $0.id == item.id }
        saveQuarantine()
        quarantineMessage = LF("已永久删除 %@", item.title)
    }

    func purgeAll() {
        let fm = FileManager.default
        for item in quarantine {
            try? fm.removeItem(at: Self.quarantineRoot.appendingPathComponent(item.id.uuidString))
        }
        quarantine.removeAll()
        saveQuarantine()
        quarantineMessage = L("隔离区已清空，空间已释放")
    }

    func remainingText(_ item: QuarantineItem) -> String {
        let sec = max(0, item.expiresAt.timeIntervalSinceNow)
        if sec >= 3600 { return LF("剩余 %@ 小时", String(max(1, Int(sec / 3600)))) }
        return LF("剩余 %@ 分钟", String(max(1, Int(sec / 60))))
    }

    // MARK: - Scanning (background)

    nonisolated static func scanAll() -> [OptimizeItem] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        var items: [OptimizeItem] = []
        var seen = Set<String>()

        func add(_ title: String, _ path: String, category: String, safety: OptimizeSafety,
                 action: OptimizeAction, detail: String, command: String? = nil, minSize: Int64 = 0) {
            guard !seen.contains(path) else { return }
            guard !isProtectedPath(path) else { return }
            guard fm.fileExists(atPath: path) else { return }
            let size = directorySize(URL(fileURLWithPath: path))
            guard size > 0, size >= minSize else { return }
            seen.insert(path)
            let cmd: String
            if let command {
                cmd = command
            } else {
                cmd = ""
            }
            items.append(OptimizeItem(title: title, detail: detail, path: path, size: size,
                                      safety: safety, category: category, command: cmd, action: action))
        }

        // 显式开发工具 / 包管理器 / 模型缓存（先加入，避免和 Caches 重复）
        add("Xcode DerivedData", home.appendingPathComponent("Library/Developer/Xcode/DerivedData").path,
            category: "开发缓存", safety: .safe, action: .remove,
            detail: "Xcode 构建缓存 · 删除后首次构建会重新生成")
        add("Xcode Archives", home.appendingPathComponent("Library/Developer/Xcode/Archives").path,
            category: "开发缓存", safety: .review, action: .trash,
            detail: "已归档 App · 先移到废纸篓，清空后释放空间")
        add("iOS DeviceSupport", home.appendingPathComponent("Library/Developer/Xcode/iOS DeviceSupport").path,
            category: "开发缓存", safety: .review, action: .trash,
            detail: "旧版本 iOS 设备符号 · 连接设备时可能重新下载")
        add("Simulator 缓存", home.appendingPathComponent("Library/Developer/CoreSimulator/Caches").path,
            category: "开发缓存", safety: .safe, action: .remove,
            detail: "模拟器运行时缓存 · 可重新生成")
        add("Simulator 设备", home.appendingPathComponent("Library/Developer/CoreSimulator/Devices").path,
            category: "开发缓存", safety: .manual, action: .manual,
            detail: "模拟器设备数据 · 建议在 Xcode 或终端用命令清理",
            command: "xcrun simctl delete unavailable")
        add("Gradle 缓存", home.appendingPathComponent(".gradle/caches").path,
            category: "包管理器缓存", safety: .review, action: .trash,
            detail: "Gradle 依赖缓存 · 删除后下次构建需重新下载")
        add("Maven 仓库", home.appendingPathComponent(".m2/repository").path,
            category: "包管理器缓存", safety: .review, action: .trash,
            detail: "Maven 本地仓库 · 删除后下次构建需重新下载")
        add("npm 缓存", home.appendingPathComponent(".npm/_cacache").path,
            category: "包管理器缓存", safety: .safe, action: .remove,
            detail: "npm 下载缓存 · 可自动重新下载")
        add("pip 缓存", home.appendingPathComponent("Library/Caches/pip").path,
            category: "包管理器缓存", safety: .safe, action: .remove,
            detail: "Python 包缓存 · 可自动重新下载")
        add("Go 模块缓存", home.appendingPathComponent("go/pkg/mod").path,
            category: "包管理器缓存", safety: .review, action: .trash,
            detail: "Go 模块下载缓存 · 删除后下次构建需重新下载")
        add("HuggingFace 缓存", home.appendingPathComponent(".cache/huggingface").path,
            category: "虚拟化与模型", safety: .review, action: .trash,
            detail: "大模型/数据集缓存 · 删除后需重新下载")
        add("Ollama 模型", home.appendingPathComponent(".ollama/models").path,
            category: "虚拟化与模型", safety: .review, action: .trash,
            detail: "本地 Ollama 模型 · 移入隔离区后需重新下载")
        add("LM Studio 模型", home.appendingPathComponent(".lmstudio/models").path,
            category: "虚拟化与模型", safety: .review, action: .trash,
            detail: "本地 LM Studio 模型 · 移入隔离区后需重新下载")
        add("Docker 数据（受保护）", home.appendingPathComponent("Library/Containers/com.docker.docker/Data").path,
            category: "虚拟化与模型", safety: .manual, action: .manual,
            detail: "Docker.raw 是磁盘映像，受保护不直接删除；请用命令清理未使用镜像、容器与缓存",
            command: "docker system prune -af --volumes")
        add("Homebrew 缓存", home.appendingPathComponent("Library/Caches/Homebrew").path,
            category: "包管理器缓存", safety: .safe, action: .remove,
            detail: "Homebrew 下载缓存 · 可用 brew cleanup -s 清理")
        add("Yarn 缓存", home.appendingPathComponent("Library/Caches/Yarn").path,
            category: "包管理器缓存", safety: .safe, action: .remove,
            detail: "Yarn 下载缓存 · 可重新下载")
        add("pnpm 存储", home.appendingPathComponent("Library/pnpm/store").path,
            category: "包管理器缓存", safety: .review, action: .trash,
            detail: "pnpm 内容寻址存储 · 移入隔离区后可用 pnpm store prune 重建")
        add("uv 缓存", home.appendingPathComponent(".cache/uv").path,
            category: "包管理器缓存", safety: .safe, action: .remove,
            detail: "uv Python 包缓存 · 可重新下载")
        add("Adobe 媒体缓存", home.appendingPathComponent("Library/Application Support/Adobe/Common/Media Cache Files").path,
            category: "创意缓存", safety: .review, action: .trash,
            detail: "Adobe 媒体缓存 · 由 Premiere / After Effects 重新生成")
        add("Adobe 缓存", home.appendingPathComponent("Library/Caches/Adobe").path,
            category: "创意缓存", safety: .safe, action: .remove,
            detail: "Adobe 应用缓存 · 可重新生成")
        add("Final Cut 备份", home.appendingPathComponent("Movies/Final Cut Pro Backups").path,
            category: "创意缓存", safety: .review, action: .trash,
            detail: "Final Cut Pro 项目备份 · 确认不需要后再移入隔离区")
        add("DaVinci Resolve 缓存", home.appendingPathComponent("Library/Application Support/Blackmagic Design/DaVinci Resolve/Cache").path,
            category: "创意缓存", safety: .review, action: .trash,
            detail: "DaVinci Resolve 渲染缓存 · 重新渲染时生成")

        // 应用缓存：~/Library/Caches 顶层子目录，取最大的若干个
        let cacheRoot = home.appendingPathComponent("Library/Caches")
        if let children = try? fm.contentsOfDirectory(at: cacheRoot, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            var found: [(URL, Int64)] = []
            for child in children {
                let name = child.lastPathComponent
                // 媒体类缓存可能触发 macOS Media Library 权限弹窗，跳过
                let lower = name.lowercased()
                if lower.contains("music") || lower.contains("media") || lower.contains("photo") || lower.contains("podcast") || lower.contains("tv") {
                    continue
                }
                let vals = try? child.resourceValues(forKeys: [.isDirectoryKey])
                guard vals?.isDirectory == true else { continue }
                let s = directorySize(child)
                if s >= 2_000_000 { found.append((child, s)) }
            }
            found.sort { $0.1 > $1.1 }
            for (url, _) in found.prefix(16) {
                let name = url.lastPathComponent
                add(name, url.path, category: "应用缓存", safety: .safe, action: .remove,
                    detail: "应用缓存 · 删除后会自动重建", minSize: 2_000_000)
            }
        }

        // 日志：~/Library/Logs 顶层，取最大的若干个
        let logRoot = home.appendingPathComponent("Library/Logs")
        if let children = try? fm.contentsOfDirectory(at: logRoot, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            var found: [(URL, Int64)] = []
            for child in children {
                let s = directorySize(child)
                if s >= 1_000_000 { found.append((child, s)) }
            }
            found.sort { $0.1 > $1.1 }
            for (url, _) in found.prefix(8) {
                add(url.lastPathComponent, url.path, category: "日志", safety: .safe, action: .remove,
                    detail: "日志文件 · 删除后应用会重新创建", minSize: 1_000_000)
            }
        }

        // 应用数据：Application Support 顶层大于 100MB 的目录
        let appSupport = home.appendingPathComponent("Library/Application Support")
        if let children = try? fm.contentsOfDirectory(at: appSupport, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            var found: [(URL, Int64)] = []
            let skipNames: Set<String> = ["Music", "Photos", "TV", "Podcasts", "Books", "MobileSync", "iTunes"]
            for child in children {
                let name = child.lastPathComponent
                // 媒体类目录会触发 macOS 的 Media Library 权限弹窗，且属于个人媒体/备份数据，不纳入系统优化扫描
                if name.hasPrefix("com.apple.") || name == "Shoubian" || skipNames.contains(name) { continue }
                let vals = try? child.resourceValues(forKeys: [.isDirectoryKey])
                guard vals?.isDirectory == true else { continue }
                let s = directorySize(child)
                if s >= 100_000_000 { found.append((child, s)) }
            }
            found.sort { $0.1 > $1.1 }
            for (url, _) in found.prefix(10) {
                add(url.lastPathComponent, url.path, category: "应用数据", safety: .review, action: .trash,
                    detail: "应用数据 · 删除会重置该应用（先移到废纸篓）", minSize: 100_000_000)
            }
        }

        // 沙盒应用数据：Containers 顶层非 Apple、非 Docker 的大目录
        let containers = home.appendingPathComponent("Library/Containers")
        if let children = try? fm.contentsOfDirectory(at: containers, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            var found: [(URL, Int64)] = []
            for child in children {
                let name = child.lastPathComponent
                let lower = name.lowercased()
                if name.hasPrefix("com.apple.") || name == "com.docker.docker" { continue }
                if lower.contains("music") || lower.contains("photo") || lower.contains("podcast") || lower.contains("tv") { continue }
                let vals = try? child.resourceValues(forKeys: [.isDirectoryKey])
                guard vals?.isDirectory == true else { continue }
                let s = directorySize(child)
                if s >= 200_000_000 { found.append((child, s)) }
            }
            found.sort { $0.1 > $1.1 }
            for (url, _) in found.prefix(8) {
                add(url.lastPathComponent, url.path, category: "应用数据", safety: .review, action: .trash,
                    detail: "沙盒应用数据 · 删除会重置该应用（先移到废纸篓）", minSize: 200_000_000)
            }
        }

        return items
    }

    nonisolated static func isProtectedPath(_ path: String) -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let std = URL(fileURLWithPath: path).standardizedFileURL.path
        let rootForbidden = ["/System", "/usr", "/bin", "/sbin", "/private", "/etc", "/var", "/Library/Keychains"]
        for root in rootForbidden {
            if std == root || std.hasPrefix(root + "/") { return true }
        }
        let homeForbidden = [
            home + "/.ssh", home + "/.gnupg", home + "/.aws", home + "/.kube", home + "/.docker",
            home + "/Library/Keychains", home + "/Library/CloudStorage", home + "/Library/Mobile Documents",
            home + "/Library/Mail", home + "/Library/Messages", home + "/Library/Photos",
            home + "/Pictures/Photos Library.photoslibrary"
        ]
        for f in homeForbidden {
            if std == f || std.hasPrefix(f + "/") { return true }
        }
        let q = quarantineRoot.standardizedFileURL.path
        if std == q || std.hasPrefix(q + "/") { return true }
        let comps = std.split(separator: "/").map(String.init)
        if comps.contains(".git") { return true }
        if let last = comps.last, last == ".env" || last.hasPrefix(".env.") { return true }
        if std.hasSuffix("Docker.raw") { return true }
        return false
    }

    nonisolated static func directorySize(_ url: URL) -> Int64 {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue {
            let attrs = try? fm.attributesOfItem(atPath: url.path)
            return Int64((attrs?[.size] as? NSNumber)?.int64Value ?? 0)
        }
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        guard let e = fm.enumerator(at: url, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true }) else { return 0 }
        var total: Int64 = 0
        for case let u as URL in e {
            guard let vals = try? u.resourceValues(forKeys: Set(keys)), vals.isRegularFile == true else { continue }
            total += Int64(vals.totalFileAllocatedSize ?? vals.fileAllocatedSize ?? 0)
        }
        return total
    }

    nonisolated static func quarantineItems(_ chosen: [OptimizeItem], retentionHours: Int) -> OptimizeCleanupResult {
        let fm = FileManager.default
        let root = quarantineRoot
        var result = OptimizeCleanupResult()
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        let indexURL = root.appendingPathComponent("index.json")
        var existing: [QuarantineItem] = []
        if let data = try? Data(contentsOf: indexURL),
           let decoded = try? JSONDecoder().decode([QuarantineItem].self, from: data) {
            existing = decoded
        }
        let now = Date()
        let expires = now.addingTimeInterval(TimeInterval(max(1, retentionHours)) * 3600)
        for item in chosen {
            if item.action == .manual { continue }
            if isProtectedPath(item.path) {
                result.errors.append("\(item.title): 受保护路径，未处理")
                continue
            }
            let url = URL(fileURLWithPath: item.path)
            guard fm.fileExists(atPath: item.path) else {
                result.errors.append("\(item.title): 文件已不存在")
                continue
            }
            if let attrs = try? fm.attributesOfItem(atPath: item.path),
               let type = attrs[.type] as? FileAttributeType, type == .typeSymbolicLink {
                result.errors.append("\(item.title): 符号链接，未处理")
                continue
            }
            let id = UUID()
            let dir = root.appendingPathComponent(id.uuidString, isDirectory: true)
            let storedName = url.lastPathComponent
            do {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                try fm.moveItem(at: url, to: dir.appendingPathComponent(storedName))
                let q = QuarantineItem(id: id, title: item.title, originalPath: item.path, storedName: storedName,
                                       category: item.category, size: item.size, createdAt: now, expiresAt: expires)
                existing.append(q)
                result.removedIDs.insert(item.id)
                result.quarantinedBytes += item.size
                result.quarantinedCount += 1
                result.log.append("隔离：\(item.displayPath) → Quarantine/\(id.uuidString.prefix(8))")
            } catch {
                try? fm.removeItem(at: dir)
                result.errors.append("\(item.title): \(error.localizedDescription)")
            }
        }
        if let data = try? JSONEncoder().encode(existing) {
            try? data.write(to: indexURL, options: .atomic)
        }
        return result
    }

    nonisolated static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
