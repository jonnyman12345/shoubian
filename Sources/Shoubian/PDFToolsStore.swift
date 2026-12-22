import Foundation
import SwiftUI
import AppKit
import PDFKit

@MainActor
final class PDFToolsStore: ObservableObject {
    enum Tab: String, CaseIterable, Identifiable {
        case edit, word, translate
        var id: String { rawValue }
        var title: String {
            switch self {
            case .edit: return "编辑页面"
            case .word: return "转 Word"
            case .translate: return "翻译"
            }
        }
        var icon: String {
            switch self {
            case .edit: return "square.grid.2x2"
            case .word: return "doc.text"
            case .translate: return "globe"
            }
        }
    }

    @Published var tab: Tab = .edit
    @Published var fileURL: URL?
    @Published var document: PDFDocument?
    @Published var revision = 0
    @Published var selectedPages: Set<Int> = []
    @Published var statusText = ""
    @Published var errorMessage: String?
    @Published var isWorking = false
    @Published var progress: Double = 0
    @Published var targetID = "en"
    @Published var sourceText = ""
    @Published var translatedText = ""
    @Published var lastOutput: URL?
    @Published var lastOutputLabel = ""

    var pageCount: Int { document?.pageCount ?? 0 }
    var fileName: String { fileURL?.deletingPathExtension().lastPathComponent ?? "文档" }
    var selectedSorted: [Int] { selectedPages.sorted() }
    var target: MeetingTarget { MeetingTarget.all.first(where: { $0.id == targetID }) ?? MeetingTarget.all.first(where: { $0.id == "en" })! }

    static var outputDirectory: URL {
        let base = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? FileManager.default.homeDirectoryForCurrentUser
        let dir = base.appendingPathComponent("手边PDF", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func uniqueURL(_ dir: URL, _ name: String) -> URL {
        let fm = FileManager.default
        var u = dir.appendingPathComponent(name)
        let ext = u.pathExtension
        let base = u.deletingPathExtension().lastPathComponent
        var i = 2
        while fm.fileExists(atPath: u.path) {
            u = dir.appendingPathComponent("\(base) (\(i))" + (ext.isEmpty ? "" : ".\(ext)"))
            i += 1
        }
        return u
    }

    func open(_ url: URL) {
        guard let doc = PDFDocument(url: url) else {
            errorMessage = L("无法打开这个 PDF 文件")
            return
        }
        fileURL = url
        document = doc
        selectedPages = []
        revision += 1
        sourceText = extractAllText()
        translatedText = ""
        lastOutput = nil
        lastOutputLabel = ""
        errorMessage = nil
        statusText = LF("已打开 · %@ 页", String(doc.pageCount))
        tab = .edit
    }

    func reset() {
        fileURL = nil
        document = nil
        selectedPages = []
        sourceText = ""
        translatedText = ""
        lastOutput = nil
        statusText = ""
        errorMessage = nil
        revision += 1
    }

    func extractAllText() -> String {
        guard let doc = document else { return "" }
        var parts: [String] = []
        for i in 0..<doc.pageCount {
            if let t = doc.page(at: i)?.string?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
                parts.append(t)
            }
        }
        return parts.joined(separator: "\n\n")
    }

    func toggleSelect(_ i: Int) {
        if selectedPages.contains(i) { selectedPages.remove(i) } else { selectedPages.insert(i) }
    }

    func movePage(_ i: Int, by delta: Int) {
        let target = i + delta
        guard let doc = document, target >= 0, target < doc.pageCount, let page = doc.page(at: i) else { return }
        doc.removePage(at: i)
        doc.insert(page, at: target)
        selectedPages = []
        revision += 1
        statusText = LF("第 %@ 页已移动到第 %@ 页", String(i + 1), String(target + 1))
    }

    func deletePage(_ i: Int) {
        guard let doc = document, doc.pageCount > 1 else { return }
        doc.removePage(at: i)
        selectedPages = []
        revision += 1
        statusText = LF("已删除第 %@ 页 · 剩余 %@ 页", String(i + 1), String(doc.pageCount))
    }

    func rotatePage(_ i: Int) {
        guard let page = document?.page(at: i) else { return }
        page.rotation = (page.rotation + 90) % 360
        revision += 1
        statusText = LF("第 %@ 页已旋转", String(i + 1))
    }

    func insertPDF(_ url: URL) {
        guard let doc = document, let other = PDFDocument(url: url) else {
            errorMessage = L("无法读取要添加的 PDF")
            return
        }
        let before = doc.pageCount
        for i in 0..<other.pageCount {
            if let page = other.page(at: i), let copy = page.copy() as? PDFPage {
                doc.insert(copy, at: doc.pageCount)
            }
        }
        revision += 1
        statusText = LF("已追加 %@ 页 · 共 %@ 页", String(doc.pageCount - before), String(doc.pageCount))
    }

    func exportEdited(selectedOnly: Bool) {
        guard let doc = document, let fileURL else { return }
        let indexes = selectedOnly ? selectedSorted : Array(0..<doc.pageCount)
        guard !indexes.isEmpty else {
            errorMessage = L("请先勾选要导出的页面")
            return
        }
        let outDoc: PDFDocument
        if indexes.count == doc.pageCount && indexes == Array(0..<doc.pageCount) {
            outDoc = doc
        } else {
            outDoc = PDFDocument()
            for i in indexes {
                if let page = doc.page(at: i), let copy = page.copy() as? PDFPage {
                    outDoc.insert(copy, at: outDoc.pageCount)
                }
            }
        }
        let suffix = selectedOnly ? "_所选页" : "_编辑"
        let url = Self.uniqueURL(Self.outputDirectory, "\(fileName)\(suffix).pdf")
        guard outDoc.write(to: url) else {
            errorMessage = L("导出 PDF 失败")
            return
        }
        lastOutput = url
        lastOutputLabel = L("编辑后的 PDF")
        statusText = LF("已导出 PDF · %@ 页", String(outDoc.pageCount))
    }

    func exportWord() {
        guard let doc = document, fileURL != nil else { return }
        var md = "# \(fileName)\n\n"
        var hasText = false
        for i in 0..<doc.pageCount {
            let t = (doc.page(at: i)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty { continue }
            hasText = true
            md += "## \(LF("第 %@ 页", String(i + 1)))\n\n\(t)\n\n"
        }
        guard hasText else {
            errorMessage = L("这个 PDF 没有可提取的文字（可能是扫描件）")
            return
        }
        do {
            let data = try MarkdownDocx.build(markdown: md, title: fileName)
            let url = Self.uniqueURL(Self.outputDirectory, "\(fileName).docx")
            try data.write(to: url, options: .atomic)
            lastOutput = url
            lastOutputLabel = L("Word 文档")
            statusText = LF("已导出 Word · %@", url.lastPathComponent)
        } catch {
            errorMessage = LF("导出 Word 失败：%@", error.localizedDescription)
        }
    }

    func startTranslate() {
        guard let doc = document, !isWorking else { return }
        let target = target
        guard !target.isNone else { return }
        var pageTexts: [(Int, String)] = []
        for i in 0..<doc.pageCount {
            let t = (doc.page(at: i)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { pageTexts.append((i, t)) }
        }
        guard !pageTexts.isEmpty else {
            errorMessage = L("这个 PDF 没有可翻译的文字（可能是扫描件）")
            return
        }
        isWorking = true
        progress = 0
        errorMessage = nil
        lastOutput = nil
        translatedText = ""
        statusText = LF("正在翻译为 %@…", target.displayName)
        Task { @MainActor in
            let llm = Self.defaultLLMConfig()
            var out = "# \(fileName) · \(target.displayName)\n\n"
            for (idx, item) in pageTexts.enumerated() {
                let res = await MeetingEngine.translate(text: item.1, target: target, llm: llm)
                switch res {
                case .success(let text):
                    out += "## \(LF("第 %@ 页", String(item.0 + 1)))\n\n\(text)\n\n"
                case .failure(let err):
                    self.errorMessage = LF("翻译失败：%@", err.message)
                    self.isWorking = false
                    self.statusText = L("翻译失败")
                    return
                }
                self.progress = Double(idx + 1) / Double(pageTexts.count)
                self.translatedText = out
            }
            if let data = MarkdownPDFRenderer.render(markdown: out, title: "\(fileName) · \(target.displayName)") {
                let url = Self.uniqueURL(Self.outputDirectory, "\(fileName)_\(target.code).pdf")
                do {
                    try data.write(to: url, options: .atomic)
                    self.lastOutput = url
                    self.lastOutputLabel = L("译文 PDF")
                } catch {
                    self.errorMessage = LF("保存译文 PDF 失败：%@", error.localizedDescription)
                }
            } else {
                self.errorMessage = L("生成译文 PDF 失败")
            }
            self.progress = 1
            self.isWorking = false
            self.statusText = LF("翻译完成 · %@ → %@", String(pageTexts.count), target.displayName)
        }
    }

    func revealOutput() {
        guard let u = lastOutput else { return }
        NSWorkspace.shared.activateFileViewerSelecting([u])
    }

    private static func defaultLLMConfig() -> VideoCutEngine.CutLLMConfig? {
        let d = UserDefaults.standard
        let key = d.string(forKey: "shoubian.llm.apiKey") ?? VideoCutStore.defaultLLMKey()
        guard !key.isEmpty else { return nil }
        let enabled = (d.object(forKey: "shoubian.llm.enabled") as? Bool) ?? true
        guard enabled else { return nil }
        let base = d.string(forKey: "shoubian.llm.baseURL") ?? ""
        let model = d.string(forKey: "shoubian.llm.model") ?? ""
        guard !base.isEmpty, !model.isEmpty else { return nil }
        return VideoCutEngine.CutLLMConfig(enabled: true, baseURL: base, model: model, apiKey: key)
    }
}
