import Foundation
import SwiftUI
import AppKit
import PDFKit
import CoreText

struct PDFEngineError: Error {
    let message: String
}

@MainActor
final class PDFToolsStore: ObservableObject {
    enum Tab: String, CaseIterable, Identifiable {
        case edit, merge, word, translate
        var id: String { rawValue }
        var title: String {
            switch self {
            case .edit: return "编辑页面"
            case .merge: return "合并 PDF"
            case .word: return "转 Word"
            case .translate: return "翻译"
            }
        }
        var icon: String {
            switch self {
            case .edit: return "square.grid.2x2"
            case .merge: return "doc.on.doc.fill"
            case .word: return "doc.text"
            case .translate: return "globe"
            }
        }
    }

    struct MergeItem: Identifiable, Equatable {
        let id = UUID()
        let url: URL
        let pageCount: Int
        let fileSize: Int64
        var name: String { url.lastPathComponent }
    }

    @Published var tab: Tab = .edit
    @Published var mergeItems: [MergeItem] = []
    @Published var mergeOutputName = "合并文档"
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
    @Published var layoutEngineReady = PDFToolsStore.detectLayoutPython() != nil
    @Published var isInstallingLayout = false
    @Published var layoutInstallMessage = ""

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

    var mergeTotalPages: Int { mergeItems.reduce(0) { $0 + $1.pageCount } }

    func addMergeFiles(_ urls: [URL]) {
        var added = 0
        var rejected: [String] = []
        for url in urls {
            guard url.isFileURL, url.pathExtension.lowercased() == "pdf" else { continue }
            guard let doc = PDFDocument(url: url) else {
                rejected.append(url.lastPathComponent)
                continue
            }
            guard !doc.isLocked else {
                rejected.append("\(url.lastPathComponent)（" + L("已加密") + "）")
                continue
            }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            mergeItems.append(MergeItem(url: url, pageCount: doc.pageCount, fileSize: Int64(size)))
            added += 1
        }
        if added > 0 {
            errorMessage = nil
            statusText = LF("已添加 %@ 个 PDF · 共 %@ 页", String(mergeItems.count), String(mergeTotalPages))
        }
        if !rejected.isEmpty {
            errorMessage = LF("以下文件无法读取，已跳过：%@", rejected.joined(separator: "、"))
        } else if added == 0 {
            errorMessage = L("请选择有效的 PDF 文件")
        }
    }

    func removeMergeItem(_ id: UUID) {
        mergeItems.removeAll { $0.id == id }
        if mergeItems.isEmpty { statusText = "" }
        else { statusText = LF("已添加 %@ 个 PDF · 共 %@ 页", String(mergeItems.count), String(mergeTotalPages)) }
    }

    func moveMergeItem(_ id: UUID, by delta: Int) {
        guard let i = mergeItems.firstIndex(where: { $0.id == id }) else { return }
        let j = i + delta
        guard j >= 0, j < mergeItems.count else { return }
        mergeItems.swapAt(i, j)
    }

    func clearMergeItems() {
        mergeItems = []
        statusText = ""
        errorMessage = nil
        lastOutput = nil
        lastOutputLabel = ""
    }

    func mergePDFs(to directory: URL? = nil) {
        guard mergeItems.count >= 2 else {
            errorMessage = L("请至少添加两个 PDF 文件")
            return
        }
        var rawName = mergeOutputName.trimmingCharacters(in: .whitespacesAndNewlines)
        if rawName.lowercased().hasSuffix(".pdf") { rawName = String(rawName.dropLast(4)) }
        rawName = rawName.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        if rawName.isEmpty { rawName = L("合并文档") }
        let outDoc = PDFDocument()
        for item in mergeItems {
            guard let doc = PDFDocument(url: item.url) else {
                errorMessage = LF("无法读取：%@", item.name)
                return
            }
            guard !doc.isLocked else {
                errorMessage = LF("无法合并加密 PDF：%@", item.name)
                return
            }
            for i in 0..<doc.pageCount {
                if let page = doc.page(at: i), let copy = page.copy() as? PDFPage {
                    outDoc.insert(copy, at: outDoc.pageCount)
                }
            }
        }
        let dir = directory ?? Self.outputDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = Self.uniqueURL(dir, "\(rawName).pdf")
        guard outDoc.write(to: url) else {
            errorMessage = L("合并 PDF 失败")
            return
        }
        errorMessage = nil
        lastOutput = url
        lastOutputLabel = L("合并后的 PDF")
        statusText = LF("已合并 %@ 个 PDF · 共 %@ 页", String(mergeItems.count), String(outDoc.pageCount))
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

    static var layoutPythonPath: String? { detectLayoutPython() }

    static func detectLayoutPython() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let base = home.appendingPathComponent(".shoubian_pdf_venv/bin")
        for name in ["python3", "python"] {
            let path = base.appendingPathComponent(name).path
            if FileManager.default.isExecutableFile(atPath: path) { return path }
        }
        return nil
    }

    func exportWord() {
        guard let doc = document, let fileURL else { return }
        guard !isWorking else { return }
        if let py = Self.detectLayoutPython() {
            layoutEngineReady = true
            let outURL = Self.uniqueURL(Self.outputDirectory, "\(fileName).docx")
            isWorking = true
            progress = 0
            errorMessage = nil
            lastOutput = nil
            lastOutputLabel = ""
            statusText = L("正在按原版式转换为 Word…")
            Task { @MainActor in
                let res = await Task.detached(priority: .userInitiated) {
                    Self.runPDF2Docx(python: py, source: fileURL, output: outURL)
                }.value
                self.isWorking = false
                self.progress = 1
                switch res {
                case .success:
                    self.lastOutput = outURL
                    self.lastOutputLabel = L("Word 文档（保留版式）")
                    self.statusText = LF("已按原版式导出 Word · %@", outURL.lastPathComponent)
                case .failure(let msg):
                    self.errorMessage = LF("保留版式转换失败：%@", msg.message)
                    self.statusText = L("转换失败")
                }
            }
            return
        }
        // 没安装 pdf2docx 时回退文字模式
        exportWordText(doc: doc)
    }

    private func exportWordText(doc: PDFDocument) {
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
            lastOutputLabel = L("Word 文档（文字模式）")
            statusText = LF("已导出 Word（文字模式） · %@", url.lastPathComponent)
        } catch {
            errorMessage = LF("导出 Word 失败：%@", error.localizedDescription)
        }
    }

    nonisolated static func runPDF2Docx(python: String, source: URL, output: URL) -> Result<Void, PDFEngineError> {
        let code = "import sys\nfrom pdf2docx import Converter\ncv = Converter(sys.argv[1])\ncv.convert(sys.argv[2])\ncv.close()\n"
        let p = Process()
        p.executableURL = URL(fileURLWithPath: python)
        p.arguments = ["-c", code, source.path, output.path]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return .failure(PDFEngineError(message: error.localizedDescription)) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        if p.terminationStatus == 0 && FileManager.default.fileExists(atPath: output.path) {
            return .success(())
        }
        let text = String(data: data, encoding: .utf8) ?? ""
        let tail = text.trimmingCharacters(in: .whitespacesAndNewlines).suffix(260)
        return .failure(PDFEngineError(message: tail.isEmpty ? "退出码 \(p.terminationStatus)" : String(tail)))
    }

    func installLayoutEngine() {
        guard !isInstallingLayout else { return }
        isInstallingLayout = true
        layoutInstallMessage = L("正在安装保留版式组件（约 380 MB，需要联网）…")
        errorMessage = nil
        let venv = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".shoubian_pdf_venv")
        Task { @MainActor in
            let res = await Task.detached(priority: .userInitiated) {
                Self.installPDF2Docx(venv: venv)
            }.value
            self.isInstallingLayout = false
            switch res {
            case .success:
                self.layoutEngineReady = Self.detectLayoutPython() != nil
                self.layoutInstallMessage = L("保留版式组件已安装，可以按原版式导出 Word")
            case .failure(let msg):
                self.layoutInstallMessage = LF("安装失败：%@", msg.message)
            }
        }
    }

    nonisolated static func installPDF2Docx(venv: URL) -> Result<Void, PDFEngineError> {
        let fm = FileManager.default
        let candidates = ["/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"]
        guard let py = candidates.first(where: { fm.isExecutableFile(atPath: $0) }) else {
            return .failure(PDFEngineError(message: "找不到 python3"))
        }
        func run(_ exe: String, _ args: [String]) -> (Int32, String) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: exe)
            p.arguments = args
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = pipe
            p.standardInput = FileHandle.nullDevice
            do { try p.run() } catch { return (-1, error.localizedDescription) }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
        }
        if !fm.isExecutableFile(atPath: venv.appendingPathComponent("bin/python").path) {
            let r = run(py, ["-m", "venv", venv.path])
            if r.0 != 0 { return .failure(PDFEngineError(message: "创建 Python 环境失败：\(r.1.suffix(200))")) }
        }
        let vpy = venv.appendingPathComponent("bin/python").path
        let attempts: [[String]] = [
            ["-m", "pip", "install", "-q", "-i", "https://pypi.tuna.tsinghua.edu.cn/simple",
             "--trusted-host", "pypi.tuna.tsinghua.edu.cn", "pdf2docx"],
            ["-m", "pip", "install", "-q", "--trusted-host", "pypi.org",
             "--trusted-host", "files.pythonhosted.org", "pdf2docx"]
        ]
        var lastOut = ""
        for args in attempts {
            let r = run(vpy, args)
            if r.0 == 0 {
                let check = run(vpy, ["-c", "import pdf2docx"])
                if check.0 == 0 { return .success(()) }
                lastOut = check.1
            } else {
                lastOut = r.1
            }
        }
        return .failure(PDFEngineError(message: lastOut.trimmingCharacters(in: .whitespacesAndNewlines).suffix(240).description))
    }

    private struct PDFTextLine {
        let pageIndex: Int
        let text: String
        let bounds: CGRect
    }

    func startTranslate() {
        guard let doc = document, let fileURL, !isWorking else { return }
        let target = target
        guard !target.isNone else { return }
        var lines: [PDFTextLine] = []
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            let box = page.bounds(for: .mediaBox)
            guard let sel = page.selection(for: box) else { continue }
            for line in sel.selectionsByLine() {
                let text = (line.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let rect = line.bounds(for: page)
                if !text.isEmpty && rect.width > 1 && rect.height > 1 {
                    lines.append(PDFTextLine(pageIndex: i, text: text, bounds: rect))
                }
            }
        }
        guard !lines.isEmpty else {
            errorMessage = L("这个 PDF 没有可翻译的文字（可能是扫描件）；请先用截图识字做 OCR")
            return
        }
        isWorking = true
        progress = 0
        errorMessage = nil
        lastOutput = nil
        translatedText = ""
        statusText = LF("正在翻译为 %@…（保持原版式）", target.displayName)

        Task { @MainActor in
            let sourceTexts = lines.map { $0.text }
            let result = await VideoCutEngine.translateLines(sourceTexts, target: target.code, job: nil)
            let translated: [String]
            switch result {
            case .success(let arr) where arr.count == sourceTexts.count:
                translated = arr
            case .success:
                self.errorMessage = L("翻译结果和原文字数对不上，已保留原文")
                self.isWorking = false
                self.statusText = L("翻译失败")
                return
            case .failure(let err):
                self.errorMessage = LF("翻译失败：%@", err.message)
                self.isWorking = false
                self.statusText = L("翻译失败")
                return
            }

            var preview = ""
            let outURL = Self.uniqueURL(Self.outputDirectory, "\(self.fileName)_\(target.code).pdf")
            self.progress = 0.9
            var renderError: String?
            let ok = Self.renderLayoutPDF(source: fileURL, output: outURL, lines: lines, translated: translated, preview: &preview, error: &renderError)
            self.translatedText = preview.trimmingCharacters(in: .whitespacesAndNewlines)
            guard ok else {
                self.errorMessage = renderError ?? L("生成译文 PDF 失败")
                self.isWorking = false
                self.statusText = L("翻译失败")
                return
            }
            self.lastOutput = outURL
            self.lastOutputLabel = L("译文 PDF")
            self.progress = 1
            self.isWorking = false
            self.statusText = LF("翻译完成 · %@ 行 → %@ · 版式保持不变", String(lines.count), target.displayName)
        }
    }

    private static func renderLayoutPDF(source: URL, output: URL, lines: [PDFTextLine], translated: [String],
                                        preview: inout String, error: inout String?) -> Bool {
        guard let srcDoc = PDFDocument(url: source) else {
            error = L("读取 PDF 失败")
            return false
        }
        var firstBox = srcDoc.page(at: 0)?.bounds(for: .mediaBox) ?? CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let consumer = CGDataConsumer(url: output as CFURL),
              let ctx = CGContext(consumer: consumer, mediaBox: &firstBox, nil) else {
            error = L("无法创建输出 PDF")
            return false
        }
        var grouped: [Int: [(PDFTextLine, String)]] = [:]
        for (idx, line) in lines.enumerated() {
            let t = idx < translated.count ? translated[idx] : line.text
            grouped[line.pageIndex, default: []].append((line, t))
        }
        let name = source.deletingPathExtension().lastPathComponent
        var previewOut = ""
        for i in 0..<srcDoc.pageCount {
            guard let page = srcDoc.page(at: i) else { continue }
            var box = page.bounds(for: .mediaBox)
            let boxData = NSData(bytes: &box, length: MemoryLayout<CGRect>.size)
            ctx.beginPDFPage([kCGPDFContextMediaBox as String: boxData] as CFDictionary)
            // 先铺白底，避免透明页面在部分渲染器下显示为黑色
            ctx.setFillColor(CGColor(gray: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: box.width, height: box.height))
            ctx.saveGState()
            if let pageRef = page.pageRef {
                let transform = pageRef.getDrawingTransform(.mediaBox, rect: box, rotate: 0, preserveAspectRatio: true)
                ctx.concatenate(transform)
                ctx.drawPDFPage(pageRef)
            }
            ctx.restoreGState()

            let pairs = grouped[i] ?? []
            if !pairs.isEmpty {
                ctx.saveGState()
                ctx.textMatrix = .identity
                var pageTexts: [String] = []
                for (line, text) in pairs {
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty { continue }
                    let rect = line.bounds
                    let cover = rect.insetBy(dx: -0.8, dy: -0.4)
                    ctx.setFillColor(CGColor(gray: 1, alpha: 1))
                    ctx.fill(cover)
                    drawFittedLine(trimmed, in: rect, ctx: ctx)
                    pageTexts.append(trimmed)
                }
                ctx.restoreGState()
                if !pageTexts.isEmpty {
                    previewOut += "\n\n## " + LF("第 %@ 页", String(i + 1)) + "\n\n" + pageTexts.joined(separator: "\n")
                }
            }
            ctx.endPDFPage()
        }
        ctx.closePDF()
        preview = "\n\n# " + name + " · " + L("译文") + previewOut
        return FileManager.default.fileExists(atPath: output.path)
    }

    private static func drawFittedLine(_ text: String, in rect: CGRect, ctx: CGContext) {
        var size = min(max(rect.height * 0.74, 4.5), 30)
        let maxWidth = max(rect.width * 0.94, 4)
        let maxHeight = max(rect.height * 1.08, 4)
        var chosenLine: CTLine?
        var chosenFont: CTFont?
        while size >= 4.2 {
            guard let font = CTFontCreateUIFontForLanguage(.system, size, nil) else { break }
            let attrs: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
            var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
            let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
            if width <= maxWidth && (ascent + descent) <= maxHeight {
                chosenLine = line
                chosenFont = font
                break
            }
            size -= 0.35
        }
        guard let line = chosenLine, let font = chosenFont else { return }
        let ascent = CTFontGetAscent(font)
        let descent = CTFontGetDescent(font)
        let y = rect.minY + (rect.height - (ascent + descent)) / 2 + descent
        ctx.textPosition = CGPoint(x: rect.minX + 0.5, y: y)
        CTLineDraw(line, ctx)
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
