import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Store

@MainActor
final class MarkdownStore: ObservableObject {
    enum ViewMode: String, CaseIterable, Identifiable {
        case edit = "编辑"
        case split = "分栏"
        case preview = "预览"
        var id: String { rawValue }
    }

    @Published var text: String = "" {
        didSet {
            guard !suppressDirty else { return }
            if !isDirty { isDirty = true }
            schedulePreview()
        }
    }
    @Published var fileName: String = isEnglishUI ? "Untitled.md" : "未命名.md"
    @Published var fileURL: URL?
    @Published var isDirty = false
    @Published var mode: ViewMode = .split
    @Published var previewHTML: String = ""
    @Published var previewText: String = ""
    @Published var isExporting = false
    @Published var exportingLabel = ""
    @Published var errorMessage: String?
    @Published var lastOutputURL: URL?
    @Published var lastAction = ""
    @Published var revealAfter = true

    private var suppressDirty = false
    private var previewWork: DispatchWorkItem?

    init() {
        suppressDirty = true
        text = MarkdownStore.sampleText
        suppressDirty = false
        previewHTML = MarkdownHTML.document(from: text, title: L("示例文档"))
        previewText = text
    }

    var displayName: String {
        (fileName as NSString).deletingPathExtension.isEmpty ? "未命名文档" : (fileName as NSString).deletingPathExtension
    }

    var wordCount: Int {
        text.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) }.count
    }

    var lineCount: Int {
        text.isEmpty ? 0 : text.components(separatedBy: "\n").count
    }

    private func refreshPreview() {
        previewHTML = MarkdownHTML.document(from: text, title: displayName)
        previewText = text
    }

    private func schedulePreview() {
        previewWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.refreshPreview()
        }
        previewWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
        // keep text view responsive; preview updates shortly after typing pauses
    }

    func loadSample() {
        suppressDirty = true
        text = MarkdownStore.sampleText
        suppressDirty = false
        fileName = isEnglishUI ? "Sample.md" : "示例文档.md"
        fileURL = nil
        isDirty = false
        mode = .split
        errorMessage = nil
        lastOutputURL = nil
        refreshPreview()
    }

    func newDocument() {
        suppressDirty = true
        text = ""
        suppressDirty = false
        fileName = isEnglishUI ? "Untitled.md" : "未命名.md"
        fileURL = nil
        isDirty = false
        mode = .split
        errorMessage = nil
        lastOutputURL = nil
        refreshPreview()
    }

    func open(_ url: URL) {
        do {
            let data = try Data(contentsOf: url)
            var content: String?
            if let s = String(data: data, encoding: .utf8) {
                content = s
            } else if let s = String(data: data, encoding: .utf16) {
                content = s
            } else if let s = String(data: data, encoding: .init(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))) {
                content = s
            }
            guard let content else {
                errorMessage = LF("无法读取文件：%@（不支持的文本编码）", url.lastPathComponent)
                return
            }
            suppressDirty = true
            text = content
            suppressDirty = false
            fileURL = url
            fileName = url.lastPathComponent
            isDirty = false
            errorMessage = nil
            lastOutputURL = nil
            refreshPreview()
        } catch {
            errorMessage = LF("无法打开文件：%@", error.localizedDescription)
        }
    }

    @discardableResult
    func save() -> Bool {
        if let fileURL {
            return write(to: fileURL)
        }
        return saveAs()
    }

    @discardableResult
    func saveAs() -> Bool {
        let panel = NSSavePanel()
        panel.title = L("保存 Markdown 文档")
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.nameFieldStringValue = fileName.hasSuffix(".md") ? fileName : fileName + ".md"
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        var target = url
        if target.pathExtension.lowercased().isEmpty { target = target.appendingPathExtension("md") }
        return write(to: target)
    }

    @discardableResult
    private func write(to url: URL) -> Bool {
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            fileURL = url
            fileName = url.lastPathComponent
            isDirty = false
            lastAction = L("已保存")
            lastOutputURL = url
            return true
        } catch {
            errorMessage = LF("保存失败：%@", error.localizedDescription)
            return false
        }
    }

    func exportPDF() {
        guard !isExporting else { return }
        let panel = NSSavePanel()
        panel.title = L("导出 PDF")
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = displayName + ".pdf"
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let url = panel.url else { return }
        isExporting = true
        exportingLabel = L("正在生成 PDF…")
        errorMessage = nil
        defer {
            isExporting = false
            exportingLabel = ""
        }
        guard let data = MarkdownPDFRenderer.render(markdown: text, title: displayName), !data.isEmpty else {
            errorMessage = L("PDF 导出失败：无法生成页面")
            return
        }
        do {
            try data.write(to: url, options: .atomic)
            lastAction = L("已导出 PDF")
            lastOutputURL = url
        } catch {
            errorMessage = LF("PDF 导出失败：%@", error.localizedDescription)
        }
    }

    func exportWord() {
        guard !isExporting else { return }
        let panel = NSSavePanel()
        panel.title = L("导出 Word 文档")
        panel.allowedContentTypes = [UTType(filenameExtension: "docx") ?? .data]
        panel.nameFieldStringValue = displayName + ".docx"
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let url = panel.url else { return }
        isExporting = true
        exportingLabel = L("正在生成 Word…")
        errorMessage = nil
        defer {
            isExporting = false
            exportingLabel = ""
        }
        do {
            let data = try MarkdownDocx.build(markdown: text, title: displayName)
            try data.write(to: url, options: .atomic)
            lastAction = L("已导出 Word")
            lastOutputURL = url
        } catch {
            errorMessage = LF("Word 导出失败：%@", error.localizedDescription)
        }
    }

    // MARK: Sample document

    static let sampleText = """
    # 手边 Markdown 示例

    欢迎使用**手边**的 Markdown 文档工具。左侧编写内容，右侧实时预览，完成后可导出为 **PDF** 或 **Word（.docx）**。

    ## 支持的内容

    - 标题（`#` ~ `######`）、**粗体**、*斜体*、~~删除线~~、`行内代码`
    - 有序 / 无序列表与任务列表
    - 引用、代码块、表格、分隔线、链接

    > 所有文件只在本机处理，不会上传到任何服务器。

    ### 任务列表

    - [x] 打开或新建 Markdown 文件
    - [x] 边写边预览
    - [ ] 导出 PDF 发给同事
    - [ ] 导出 Word 继续排版

    ### 代码块

    ```swift
    let app = "手边"
    print("正在使用 \\(app) 编辑 Markdown")
    ```

    ### 表格

    | 功能 | 快捷键 / 位置 | 说明 |
    | --- | --- | --- |
    | 保存 | 工具栏「保存」 | 首次保存会询问位置 |
    | 导出 PDF | 右下角按钮 | A4 排版，保留标题、表格与代码样式 |
    | 导出 Word | 右下角按钮 | 生成标准 .docx，可用 Word / Pages 打开 |

    ---

    更多用法：点击左上角「打开…」选择已有的 `.md` 文件，或直接把文件拖进窗口。
    """
}
