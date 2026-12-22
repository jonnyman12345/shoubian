import Foundation
import SwiftUI
import AppKit

struct RenameItem: Identifiable {
    let id: UUID
    let url: URL
    let oldName: String
    var newName: String
    var conflict: Bool = false
    var unchanged: Bool = false
}

struct RenameUndo {
    let old: URL
    let new: URL
}

@MainActor
final class RenameStore: ObservableObject {
    @Published var items: [RenameItem] = [] { didSet { if !suppressRecompute { recompute() } } }
    @Published var statusText = ""
    @Published var errorMessage: String?
    @Published var undoBatches: [[RenameUndo]] = []

    @Published var prefix: String = "" { didSet { recompute() } }
    @Published var separator: String = "_" { didSet { recompute() } }
    @Published var useSequence = false { didSet { recompute() } }
    @Published var seqStart = 1 { didSet { recompute() } }
    @Published var seqDigits = 2 { didSet { recompute() } }
    @Published var useDate = false { didSet { recompute() } }
    @Published var dateFormat = "yyyyMMdd" { didSet { recompute() } }
    @Published var dateFromFile = true { didSet { recompute() } }
    @Published var findText = "" { didSet { recompute() } }
    @Published var replaceText = "" { didSet { recompute() } }

    private var suppressRecompute = false

    var conflictCount: Int { items.filter { $0.conflict && !$0.unchanged }.count }
    var changeCount: Int { items.filter { !$0.unchanged }.count }
    var canExecute: Bool { !items.isEmpty && changeCount > 0 && conflictCount == 0 }
    var undoCount: Int { undoBatches.last?.count ?? 0 }

    func add(urls: [URL]) {
        var files: [URL] = []
        let fm = FileManager.default
        for u in urls {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue,
               let children = try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
                for c in children {
                    let rv = try? c.resourceValues(forKeys: [.isRegularFileKey])
                    if rv?.isRegularFile == true { files.append(c) }
                }
            } else {
                files.append(u)
            }
        }
        var added = 0
        for u in files {
            if items.contains(where: { $0.url.path == u.path }) { continue }
            items.append(RenameItem(id: UUID(), url: u, oldName: u.lastPathComponent, newName: u.lastPathComponent))
            added += 1
        }
        if added > 0 {
            errorMessage = nil
            statusText = LF("已添加 %@ 个文件", String(added))
            recompute()
            sortItems()
        }
    }

    private func sortItems() {
        suppressRecompute = true
        items.sort { $0.oldName.localizedStandardCompare($1.oldName) == .orderedAscending }
        suppressRecompute = false
        recompute()
    }

    func chooseFiles() {
        let p = NSOpenPanel()
        p.canChooseFiles = true
        p.canChooseDirectories = false
        p.allowsMultipleSelection = true
        p.title = L("选择要重命名的文件")
        if p.runModal() == .OK { add(urls: p.urls) }
    }

    func chooseFolder() {
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.allowsMultipleSelection = false
        p.title = L("选择文件夹（重命名其中的文件）")
        if p.runModal() == .OK, let u = p.url { add(urls: [u]) }
    }

    func clear() {
        suppressRecompute = true
        items = []
        suppressRecompute = false
        statusText = ""
        errorMessage = nil
    }

    func remove(_ item: RenameItem) {
        suppressRecompute = true
        items.removeAll { $0.id == item.id }
        suppressRecompute = false
        recompute()
    }

    private func dateString(for url: URL) -> String {
        let date: Date
        if dateFromFile,
           let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let d = attrs[.modificationDate] as? Date {
            date = d
        } else {
            date = Date()
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = dateFormat
        return f.string(from: date)
    }

    func recompute() {
        guard !suppressRecompute else { return }
        let currentItems = items
        var seen: [String: Int] = [:]
        var out: [RenameItem] = []
        out.reserveCapacity(currentItems.count)
        for (i, var item) in currentItems.enumerated() {
            let url = item.url
            let ext = url.pathExtension
            let stem = url.deletingPathExtension().lastPathComponent
            var base = stem
            if !findText.isEmpty {
                base = base.replacingOccurrences(of: findText, with: replaceText)
            }
            var parts: [String] = []
            let pre = prefix
            if !pre.isEmpty { parts.append(pre) }
            if pre.isEmpty || !base.isEmpty { parts.append(base) }
            if useSequence {
                parts.append(String(format: "%0\(max(1, seqDigits))d", seqStart + i))
            }
            if useDate {
                parts.append(dateString(for: url))
            }
            var composed = parts.joined(separator: separator)
            if composed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { composed = "文件" }
            let newName = ext.isEmpty ? composed : composed + "." + ext
            item.newName = newName
            item.unchanged = (newName == item.oldName)
            var conflict = false
            if !item.unchanged {
                let dest = url.deletingLastPathComponent().appendingPathComponent(newName)
                if FileManager.default.fileExists(atPath: dest.path) { conflict = true }
                let key = dest.path.lowercased()
                if seen[key] != nil { conflict = true } else { seen[key] = i }
            } else {
                let key = url.path.lowercased()
                if seen[key] != nil { conflict = true } else { seen[key] = i }
            }
            item.conflict = conflict
            out.append(item)
        }
        suppressRecompute = true
        items = out
        suppressRecompute = false
    }

    func execute() {
        recompute()
        guard !items.isEmpty else { return }
        guard conflictCount == 0 else {
            errorMessage = LF("有 %@ 个目标文件名冲突，请调整前缀 / 替换规则", String(conflictCount))
            return
        }
        let targets = items.filter { !$0.unchanged }
        guard !targets.isEmpty else {
            statusText = L("文件名没有变化")
            return
        }
        var mapping: [RenameUndo] = []
        var failures: [String] = []
        for item in targets {
            let dest = item.url.deletingLastPathComponent().appendingPathComponent(item.newName)
            do {
                try FileManager.default.moveItem(at: item.url, to: dest)
                mapping.append(RenameUndo(old: item.url, new: dest))
            } catch {
                failures.append("\(item.oldName) → \(item.newName)：\(error.localizedDescription)")
            }
        }
        if !mapping.isEmpty {
            undoBatches.append(mapping)
            if undoBatches.count > 8 { undoBatches.removeFirst(undoBatches.count - 8) }
        }
        suppressRecompute = true
        items = []
        suppressRecompute = false
        if failures.isEmpty {
            statusText = LF("已重命名 %@ 个文件", String(mapping.count))
            errorMessage = nil
        } else {
            statusText = LF("完成 %@ 个，失败 %@ 个", String(mapping.count), String(failures.count))
            errorMessage = failures.prefix(4).joined(separator: "\n")
        }
    }

    func undoLast() {
        guard let batch = undoBatches.popLast(), !batch.isEmpty else { return }
        var failures: [String] = []
        var count = 0
        for item in batch.reversed() {
            let fm = FileManager.default
            guard fm.fileExists(atPath: item.new.path) else {
                failures.append("\(item.new.lastPathComponent)：文件已不存在")
                continue
            }
            if fm.fileExists(atPath: item.old.path) {
                failures.append("\(item.old.lastPathComponent)：原名已被占用")
                continue
            }
            do {
                try fm.moveItem(at: item.new, to: item.old)
                count += 1
            } catch {
                failures.append("\(item.new.lastPathComponent)：\(error.localizedDescription)")
            }
        }
        if failures.isEmpty {
            statusText = LF("已撤销 %@ 个重命名", String(count))
            errorMessage = nil
        } else {
            statusText = LF("已撤销 %@ 个，失败 %@ 个", String(count), String(failures.count))
            errorMessage = failures.prefix(4).joined(separator: "\n")
        }
    }
}
