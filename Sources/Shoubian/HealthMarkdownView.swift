import SwiftUI

/// 健康小助手回答的 Markdown 渲染（复用 MD文档编辑器 的原生解析器，紧凑聊天排版）。
struct HealthMarkdownView: View {
    let markdown: String

    var body: some View {
        let blocks = MDParser.parse(markdown)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
            if r.code { a.backgroundColor = Color(hex: 0xF0F2F4) }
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
            let sizes: [CGFloat] = [19, 16.5, 15, 14, 13.5, 13]
            let size = sizes[min(max(level - 1, 0), 5)]
            VStack(alignment: .leading, spacing: 5) {
                Text(inlineText(text, size: size, bold: true, color: Color(hex: 0x111113)))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                if level <= 2 {
                    Rectangle().fill(Color(hex: 0xE8F2EE)).frame(height: 1)
                }
            }
            .padding(.top, level == 1 ? 2 : 5)

        case .paragraph(let text):
            Text(inlineText(text, size: 13.5))
                .lineSpacing(4.5)
                .fixedSize(horizontal: false, vertical: true)

        case .list(let ordered, let items):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                    let parts = listParts(item, ordered: ordered, index: idx)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(parts.prefix)
                            .font(.system(size: 13))
                            .foregroundColor(ordered ? Color(hex: 0x6E6E73) : Color(hex: 0x0E9F6E))
                            .frame(width: 18, alignment: .trailing)
                        Text(inlineText(parts.text, size: 13.5))
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.leading, 1)

        case .quote(let text):
            HStack(spacing: 0) {
                Rectangle().fill(Color(hex: 0x2BC48A)).frame(width: 3)
                Text(inlineText(text, size: 12.5, italic: true, color: Color(hex: 0x4A5A54)))
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: 0xF2FBF7))
            }
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

        case .code(let language, let text):
            VStack(alignment: .leading, spacing: 4) {
                if !language.isEmpty {
                    Text(language)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(Color(hex: 0x9A9AA0))
                }
                Text(verbatim: text)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(Color(hex: 0x24292F))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(10)
            .background(Color(hex: 0xF6F7F9), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xE8E9ED), lineWidth: 1))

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
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color(hex: 0xE3E4E8), lineWidth: 0.6))
            .padding(.vertical, 2)

        case .rule:
            Rectangle().fill(Color(hex: 0xE6E6EA)).frame(height: 1).padding(.vertical, 4)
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
                Text(inlineText(c < cells.count ? cells[c] : "", size: 11.5, bold: header))
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(header ? Color(hex: 0xF2FBF7) : (index % 2 == 1 ? Color(hex: 0xFBFCFD) : Color.white))
                    .overlay(Rectangle().stroke(Color(hex: 0xE3E4E8), lineWidth: 0.5))
            }
        }
    }
}
