import SwiftUI
import AppKit

struct MarkdownView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var store: MarkdownStore
    @State private var showSuccess = false
    @State private var successTitle = ""
    @State private var successMessage = ""
    @State private var successURL: URL?

    var body: some View {
        VStack(spacing: 0) {
            topbar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            toolbar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            content
        }
        .background(Color.white)
        .onChange(of: store.lastOutputURL) { _, url in
            guard let url else { return }
            successURL = url
            successTitle = store.lastAction.isEmpty ? "完成" : store.lastAction
            let size = ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value) ?? 0
            successMessage = "\(url.lastPathComponent) · \(formatBytes(size))"
            showSuccess = true
            app.addRecent(path: url.path, name: url.lastPathComponent, tool: "markdown",
                          detail: store.lastAction.isEmpty ? "Markdown 文档" : store.lastAction)
            if store.revealAfter {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        }
        .alert(successTitle, isPresented: $showSuccess) {
            Button("在访达中显示") {
                if let u = successURL { NSWorkspace.shared.activateFileViewerSelecting([u]) }
            }
            Button("好", role: .cancel) { }
        } message: {
            Text(successMessage)
        }
        .alert("出错了", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { }
        } message: {
            Text(LocalizedStringKey(store.errorMessage ?? ""))
        }
    }

    // MARK: top bar

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("MD文档编辑器").font(.system(size: 19, weight: .semibold))
            HStack(spacing: 6) {
                Text(store.fileName)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.sub)
                    .lineLimit(1)
                if store.isDirty {
                    Circle().fill(Color(hex: 0xE8840B)).frame(width: 6, height: 6)
                }
                Text(LF("· %@ 字 · %@ 行", String(store.wordCount), String(store.lineCount)))
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: 0x9A9AA0))
            }
            Spacer()
            ChipView(icon: "lock.fill", text: "本地编辑 · 文件不上传")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    // MARK: toolbar

    private var toolbar: some View {
        HStack(spacing: 6) {
            Button("新建") { store.newDocument() }
                .buttonStyle(GhostButtonStyle(height: 29, horizontal: 10, fontSize: 12))
            Button("打开…") { app.chooseMarkdown() }
                .buttonStyle(GhostButtonStyle(height: 29, horizontal: 10, fontSize: 12))
            Button("保存") { store.save() }
                .buttonStyle(GhostButtonStyle(height: 29, horizontal: 10, fontSize: 12))

            Rectangle().fill(Color(hex: 0xE8E8EC)).frame(width: 1, height: 18)
                .padding(.horizontal, 4)

            Picker("", selection: $store.mode) {
                ForEach(MarkdownStore.ViewMode.allCases) { m in
                    Text(LocalizedStringKey(m.rawValue)).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 170)
            .help(L("切换 编辑 / 分栏 / 预览"))

            Spacer()

            if store.isExporting {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(LocalizedStringKey(store.exportingLabel))
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.sub)
                }
                .padding(.trailing, 4)
            }

            Button {
                store.exportWord()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "doc.text").font(.system(size: 11.5, weight: .medium))
                    Text("导出 Word")
                }
            }
            .buttonStyle(GhostButtonStyle(height: 29, horizontal: 10, fontSize: 12))
            .disabled(store.isExporting)
            .help("导出为 Word .docx 文档")

            Button {
                store.exportPDF()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.down.doc").font(.system(size: 11.5, weight: .medium))
                    Text("导出 PDF")
                }
            }
            .buttonStyle(PrimaryButtonStyle(height: 29, horizontal: 11, fontSize: 12))
            .disabled(store.isExporting)
            .help("导出为 A4 PDF")
        }
        .padding(.horizontal, 26)
        .frame(height: 46)
        .background(Color(hex: 0xFAFAFB))
    }

    // MARK: content

    private var content: some View {
        HStack(spacing: 0) {
            if store.mode == .edit || store.mode == .split {
                editorPane
            }
            if store.mode == .split {
                Rectangle().fill(Color(hex: 0xE6E6EA)).frame(width: 1)
            }
            if store.mode == .preview || store.mode == .split {
                previewPane
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var editorPane: some View {
        VStack(spacing: 0) {
            paneHeader(title: "编辑", detail: "Markdown 源码")
            TextEditor(text: $store.text)
                .font(.system(size: 13.5, design: .monospaced))
                .foregroundColor(Color(hex: 0x1D1D1F))
                .lineSpacing(4)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 260)
    }

    private var previewPane: some View {
        VStack(spacing: 0) {
            paneHeader(title: "预览", detail: "排版与导出效果一致")
            MarkdownPreview(markdown: store.previewText)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 260)
    }

    private func paneHeader(title: String, detail: String) -> some View {
        HStack(spacing: 8) {
            Text(LocalizedStringKey(title))
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Color(hex: 0x6E6E73))
            Text(LocalizedStringKey(detail))
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0xA0A0A6))
            Spacer()
        }
        .padding(.horizontal, 16)
        .frame(height: 30)
        .background(Color(hex: 0xFAFAFB))
        .overlay(Rectangle().fill(Color(hex: 0xF0F0F3)).frame(height: 1), alignment: .bottom)
    }
}

// MARK: - Native Markdown preview (SwiftUI, no WebKit)

struct MarkdownPreview: View {
    let markdown: String

    var body: some View {
        ScrollView {
            let blocks = MDParser.parse(markdown)
            VStack(alignment: .leading, spacing: 10) {
                if blocks.isEmpty {
                    Text("在左侧输入 Markdown，这里会实时显示预览。")
                        .font(.system(size: 13))
                        .foregroundColor(Theme.faint)
                        .padding(.top, 24)
                } else {
                    ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                        blockView(block)
                    }
                }
            }
            .padding(.horizontal, 34)
            .padding(.top, 26)
            .padding(.bottom, 60)
            .frame(maxWidth: 880, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.white)
        .textSelection(.enabled)
    }

    private func inlineText(_ text: String, size: CGFloat, bold: Bool = false, italic: Bool = false,
                            color: Color = Color(hex: 0x1D1D1F)) -> AttributedString {
        var out = AttributedString()
        for r in MDInline.parse(text) {
            var a = AttributedString(r.text)
            let runSize = r.code ? size * 0.9 : size
            var font: Font
            if r.code {
                font = .system(size: runSize, weight: (r.bold || bold) ? .semibold : .regular, design: .monospaced)
            } else {
                font = .system(size: runSize, weight: (r.bold || bold) ? .semibold : .regular)
            }
            if r.italic || italic { font = font.italic() }
            a.font = font
            a.foregroundColor = color
            if r.strike { a.strikethroughStyle = .single }
            if r.code { a.backgroundColor = Color(hex: 0xF2F3F5) }
            if let link = r.link, let url = URL(string: link) {
                a.link = url
                a.foregroundColor = Color(hex: 0x0071E3)
            }
            out += a
        }
        return out
    }

    @ViewBuilder
    private func blockView(_ block: MDBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            let sizes: [CGFloat] = [24, 19, 16, 14, 13, 12.5]
            let size = sizes[min(max(level - 1, 0), 5)]
            VStack(alignment: .leading, spacing: 8) {
                Text(inlineText(text, size: size, bold: true, color: Color(hex: 0x111113)))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                if level == 1 {
                    Rectangle().fill(Color(hex: 0xECECF0)).frame(height: 1)
                }
            }
            .padding(.top, level == 1 ? 0 : 8)

        case .paragraph(let text):
            Text(inlineText(text, size: 13.5))
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)

        case .list(let ordered, let items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                    let parts = listParts(item, ordered: ordered, index: idx)
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(parts.prefix)
                            .font(.system(size: 13.5))
                            .foregroundColor(ordered ? Color(hex: 0x6E6E73) : Color(hex: 0x0071E3))
                            .frame(width: 20, alignment: .trailing)
                        Text(inlineText(parts.text, size: 13.5))
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.leading, 2)

        case .quote(let text):
            HStack(spacing: 0) {
                Rectangle().fill(Color(hex: 0x4C9AFF)).frame(width: 3)
                Text(inlineText(text, size: 13, italic: true, color: Color(hex: 0x4A4A52)))
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: 0xF7F9FC))
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

        case .code(let language, let text):
            VStack(alignment: .leading, spacing: 6) {
                if !language.isEmpty {
                    Text(language)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(Color(hex: 0x9A9AA0))
                }
                Text(verbatim: text)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(Color(hex: 0x24292F))
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(13)
            .background(Color(hex: 0xF6F7F9), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color(hex: 0xE8E9ED), lineWidth: 1))

        case .table(let headers, let rows):
            let cols = max(headers.count, rows.map { $0.count }.max() ?? 0)
            VStack(spacing: 0) {
                if cols > 0 {
                    tableRow(headers, cols: cols, header: true, index: 0)
                    ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
                        tableRow(row, cols: cols, header: false, index: idx)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

        case .rule:
            Rectangle().fill(Color(hex: 0xE6E6EA)).frame(height: 1).padding(.vertical, 6)
        }
    }

    private func listParts(_ item: String, ordered: Bool, index: Int) -> (prefix: String, text: String) {
        var prefix = ordered ? "\(index + 1)." : "•"
        var text = item
        if text.hasPrefix("[ ] ") || text.hasPrefix("[x] ") || text.hasPrefix("[X] ") {
            let checked = !text.hasPrefix("[ ] ")
            text = String(text.dropFirst(4))
            prefix = checked ? "☑" : "☐"
        }
        return (prefix, text)
    }

    private func tableRow(_ cells: [String], cols: Int, header: Bool, index: Int) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(0..<cols, id: \.self) { c in
                Text(inlineText(c < cells.count ? cells[c] : "", size: 12.5, bold: header))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(header ? Color(hex: 0xF6F8FB) : (index % 2 == 1 ? Color(hex: 0xFBFCFD) : Color.white))
                    .overlay(Rectangle().stroke(Color(hex: 0xE3E4E8), lineWidth: 0.6))
            }
        }
    }
}
