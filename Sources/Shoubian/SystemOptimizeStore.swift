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
        case .manual: return "手动"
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
    var safeBytes: Int64 = 0
    var trashBytes: Int64 = 0
    var errors: [String] = []
    var log: [String] = []
}

enum OptimizeFilter: String, CaseIterable, Identifiable {
    case all, safe, review, manual
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "全部"
        case .safe: return "安全"
        case .review: return "需确认"
        case .manual: return "手动"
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
    @Published var lastSafeFreed: Int64 = 0
    @Published var lastTrashed: Int64 = 0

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
        let order = ["应用缓存", "日志", "开发缓存", "包管理器缓存", "应用数据", "虚拟化与模型"]
        let groups = Dictionary(grouping: filteredItems, by: { $0.category })
        return groups.keys.sorted { a, b in
            let ia = order.firstIndex(of: a) ?? 99
            let ib = order.firstIndex(of: b) ?? 99
            if ia != ib { return ia < ib }
            return a < b
        }.map { ($0, (groups[$0] ?? []).sorted { $0.size > $1.size }) }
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
        statusText = L("正在清理所选项目…")
        errorMessage = nil
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                SystemOptimizeStore.cleanItems(chosen)
            }.value
            self.isCleaning = false
            self.cleanupResult = result
            self.lastSafeFreed = result.safeBytes
            self.lastTrashed = result.trashBytes
            self.items.removeAll { result.removedIDs.contains($0.id) }
            self.selected.subtract(result.removedIDs)
            self.pendingItems = []
            self.statusText = LF("清理完成 · 已释放 %@", SystemFormat.storage(UInt64(max(0, result.safeBytes))))
            self.showResult = true
        }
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
            guard fm.fileExists(atPath: path) else { return }
            let size = directorySize(URL(fileURLWithPath: path))
            guard size > 0, size >= minSize else { return }
            seen.insert(path)
            let cmd: String
            if let command {
                cmd = command
            } else {
                let q = shellQuote(path)
                switch action {
                case .remove: cmd = "rm -rf -- \(q)"
                case .trash: cmd = "mv \(q) ~/.Trash/"
                case .manual: cmd = ""
                }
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
            detail: "npm 下载缓存 · 可自动重新下载", command: "npm cache clean --force")
        add("pip 缓存", home.appendingPathComponent("Library/Caches/pip").path,
            category: "包管理器缓存", safety: .safe, action: .remove,
            detail: "Python 包缓存 · 可自动重新下载", command: "python3 -m pip cache purge")
        add("Go 模块缓存", home.appendingPathComponent("go/pkg/mod").path,
            category: "包管理器缓存", safety: .review, action: .trash,
            detail: "Go 模块下载缓存 · 删除后下次构建需重新下载")
        add("HuggingFace 缓存", home.appendingPathComponent(".cache/huggingface").path,
            category: "虚拟化与模型", safety: .review, action: .trash,
            detail: "大模型/数据集缓存 · 删除后需重新下载")
        add("Ollama 模型", home.appendingPathComponent(".ollama/models").path,
            category: "虚拟化与模型", safety: .review, action: .trash,
            detail: "本地 Ollama 模型 · 删除后需重新下载")
        add("Docker 数据", home.appendingPathComponent("Library/Containers/com.docker.docker/Data").path,
            category: "虚拟化与模型", safety: .review, action: .trash,
            detail: "Docker 镜像/容器/卷数据 · 删除会重置 Docker")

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
                if name.hasPrefix("com.apple.") || skipNames.contains(name) { continue }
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

    nonisolated static func cleanItems(_ chosen: [OptimizeItem]) -> OptimizeCleanupResult {
        let fm = FileManager.default
        var result = OptimizeCleanupResult()
        for item in chosen {
            switch item.action {
            case .manual:
                continue
            case .remove:
                do {
                    try fm.removeItem(atPath: item.path)
                    result.removedIDs.insert(item.id)
                    result.safeBytes += item.size
                    result.log.append("rm -rf -- \(shellQuote(item.path))")
                } catch {
                    result.errors.append("\(item.title): \(error.localizedDescription)")
                }
            case .trash:
                do {
                    try fm.trashItem(at: URL(fileURLWithPath: item.path), resultingItemURL: nil)
                    result.removedIDs.insert(item.id)
                    result.trashBytes += item.size
                    result.log.append("mv \(shellQuote(item.path)) ~/.Trash/")
                } catch {
                    result.errors.append("\(item.title): \(error.localizedDescription)")
                }
            }
        }
        return result
    }

    nonisolated static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
