import AppKit
import CoreText

/// Native Markdown → PDF renderer (CoreGraphics + CoreText), no WebKit dependency.
/// A4 pages with margins, headings, paragraphs, lists, quotes, code blocks and tables.
enum MarkdownPDFRenderer {
    static func render(markdown: String, title: String = "文档") -> Data? {
        let blocks = MDParser.parse(markdown)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else { return nil }
        var box = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
        guard let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return nil }
        let r = Renderer(ctx: ctx, page: box)
        r.beginPage()
        r.drawBlocks(blocks)
        r.endPage()
        ctx.closePDF()
        return data as Data
    }
}

private final class Renderer {
    let ctx: CGContext
    let page: CGRect
    let margin: CGFloat = 52
    let contentWidth: CGFloat
    var yTop: CGFloat = 52
    var pageCount = 0

    init(ctx: CGContext, page: CGRect) {
        self.ctx = ctx
        self.page = page
        self.contentWidth = page.width - 104
    }

    func beginPage() {
        ctx.beginPDFPage(nil)
        pageCount += 1
        yTop = margin
    }

    func endPage() {
        ctx.endPDFPage()
    }

    func newPage() {
        ctx.endPDFPage()
        beginPage()
    }

    func ensureSpace(_ h: CGFloat) {
        if yTop + h > page.height - margin {
            newPage()
        }
    }

    func skip(_ h: CGFloat) {
        yTop += h
        if yTop > page.height - margin + 60 { newPage() }
    }

    // MARK: Attributed helpers

    func inline(_ text: String, size: CGFloat, color: NSColor = NSColor(calibratedWhite: 0.11, alpha: 1),
                bold: Bool = false, italic: Bool = false, mono: Bool = false) -> NSAttributedString {
        let runs = MDInline.parse(text)
        let out = NSMutableAttributedString()
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 4
        para.lineBreakMode = .byWordWrapping
        for r in runs {
            var font: NSFont
            let runSize = r.code ? size * 0.9 : size
            if r.code {
                font = NSFont.monospacedSystemFont(ofSize: runSize, weight: .regular)
            } else if r.bold || bold {
                font = NSFont.systemFont(ofSize: runSize, weight: .semibold)
                if r.italic || italic { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
            } else if r.italic || italic {
                font = NSFontManager.shared.convert(NSFont.systemFont(ofSize: runSize), toHaveTrait: .italicFontMask)
            } else {
                font = NSFont.systemFont(ofSize: runSize)
            }
            var attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: para
            ]
            if r.strike { attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            if let link = r.link, !link.isEmpty {
                attrs[.foregroundColor] = NSColor(calibratedRed: 0.0, green: 0.44, blue: 0.89, alpha: 1)
                attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
            }
            if r.code {
                attrs[.backgroundColor] = NSColor(calibratedWhite: 0.95, alpha: 1)
            }
            out.append(NSAttributedString(string: r.text, attributes: attrs))
        }
        return out
    }

    struct LineBox {
        let line: CTLine
        let width: CGFloat
        let ascent: CGFloat
        let descent: CGFloat
        let leading: CGFloat
    }

    func breakLines(_ attr: NSAttributedString, width: CGFloat) -> [LineBox] {
        guard attr.length > 0 else { return [] }
        let ts = CTTypesetterCreateWithAttributedString(attr)
        var start = 0
        var boxes: [LineBox] = []
        while start < attr.length {
            var count = CTTypesetterSuggestLineBreak(ts, start, Double(width))
            if count <= 0 { count = 1 }
            let line = CTTypesetterCreateLine(ts, CFRange(location: start, length: count))
            var a: CGFloat = 0, d: CGFloat = 0, l: CGFloat = 0
            let w = CGFloat(CTLineGetTypographicBounds(line, &a, &d, &l))
            boxes.append(LineBox(line: line, width: w, ascent: a, descent: d, leading: l))
            start += count
        }
        return boxes
    }

    func drawLine(_ box: LineBox, x: CGFloat, top: CGFloat) {
        let baseline = page.height - (top + box.ascent)
        ctx.textPosition = CGPoint(x: x, y: baseline)
        CTLineDraw(box.line, ctx)
    }

    /// Draw wrapped attributed text at absolute x, width; advances yTop. Returns height drawn.
    @discardableResult
    func drawText(_ attr: NSAttributedString, x: CGFloat, width: CGFloat, lineSpacing: CGFloat = 3) -> CGFloat {
        let boxes = breakLines(attr, width: width)
        var total: CGFloat = 0
        for box in boxes {
            let h = box.ascent + box.descent + box.leading
            if yTop + h > page.height - margin { newPage() }
            drawLine(box, x: x, top: yTop)
            yTop += h + lineSpacing
            total += h + lineSpacing
        }
        return total
    }

    func measure(_ attr: NSAttributedString, width: CGFloat, lineSpacing: CGFloat = 3) -> CGFloat {
        let boxes = breakLines(attr, width: width)
        var total: CGFloat = 0
        for b in boxes { total += b.ascent + b.descent + b.leading + lineSpacing }
        return total
    }

    // MARK: Blocks

    func drawBlocks(_ blocks: [MDBlock]) {
        for block in blocks {
            switch block {
            case .heading(let level, let text):
                drawHeading(level: level, text: text)
            case .paragraph(let text):
                drawText(inline(text, size: 11.5), x: margin, width: contentWidth)
                skip(8)
            case .list(let ordered, let items):
                drawList(ordered: ordered, items: items)
            case .quote(let text):
                drawQuote(text)
            case .code(let language, let code):
                _ = language
                drawCode(code)
            case .table(let headers, let rows):
                drawTable(headers: headers, rows: rows)
            case .rule:
                drawRule()
            }
        }
    }

    func drawHeading(level: Int, text: String) {
        let sizes: [CGFloat] = [21, 16.5, 14, 12.5, 11.5, 11]
        let size = sizes[min(max(level - 1, 0), 5)]
        skip(level == 1 ? 4 : 8)
        let attr = inline(text, size: size, color: NSColor(calibratedWhite: 0.07, alpha: 1), bold: true)
        let h = drawText(attr, x: margin, width: contentWidth)
        if level == 1 {
            ctx.setStrokeColor(NSColor(calibratedWhite: 0.90, alpha: 1).cgColor)
            ctx.setLineWidth(0.8)
            ctx.move(to: CGPoint(x: margin, y: page.height - yTop + 2))
            ctx.addLine(to: CGPoint(x: margin + contentWidth, y: page.height - yTop + 2))
            ctx.strokePath()
            skip(10)
        } else {
            skip(7 + CGFloat(h * 0))
        }
    }

    func drawList(ordered: Bool, items: [String]) {
        for (idx, item) in items.enumerated() {
            var text = item
            var prefix = ordered ? "\(idx + 1)." : "•"
            if text.hasPrefix("[ ] ") || text.hasPrefix("[x] ") || text.hasPrefix("[X] ") {
                let checked = !text.hasPrefix("[ ] ")
                text = String(text.dropFirst(4))
                prefix = checked ? "☑" : "☐"
            }
            let prefixAttr = inline(prefix, size: 11.5)
            let bodyAttr = inline(text, size: 11.5)
            let boxes = breakLines(bodyAttr, width: contentWidth - 22)
            let firstH = boxes.first.map { $0.ascent + $0.descent + $0.leading } ?? 14
            ensureSpace(firstH)
            let top = yTop
            drawLine(LineBox(line: CTLineCreateWithAttributedString(prefixAttr), width: 0, ascent: firstH * 0.8, descent: 0, leading: 0),
                     x: margin + 4, top: top)
            drawText(bodyAttr, x: margin + 20, width: contentWidth - 22)
            skip(4)
        }
        skip(4)
    }

    func drawQuote(_ text: String) {
        let attr = inline(text, size: 11.5, color: NSColor(calibratedWhite: 0.30, alpha: 1), italic: true)
        let width = contentWidth - 28
        let h = measure(attr, width: width)
        ensureSpace(min(h + 16, page.height - 2 * margin))
        let top = yTop - 4
        let bottomY = page.height - (top + h + 14)
        let rect = CGRect(x: margin, y: bottomY, width: contentWidth, height: h + 14)
        ctx.setFillColor(NSColor(calibratedRed: 0.965, green: 0.975, blue: 0.992, alpha: 1).cgColor)
        ctx.fill(rect)
        ctx.setFillColor(NSColor(calibratedRed: 0.30, green: 0.60, blue: 1.0, alpha: 1).cgColor)
        ctx.fill(CGRect(x: margin, y: bottomY, width: 2.5, height: h + 14))
        yTop = top + 7
        drawText(attr, x: margin + 14, width: width)
        skip(10)
    }

    func drawCode(_ code: String) {
        let lines = code.components(separatedBy: "\n")
        let attr = NSMutableAttributedString()
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 2
        para.lineBreakMode = .byCharWrapping
        for (i, line) in lines.enumerated() {
            let seg = NSAttributedString(string: i == 0 ? line : "\n" + line, attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 9.2, weight: .regular),
                .foregroundColor: NSColor(calibratedWhite: 0.14, alpha: 1),
                .paragraphStyle: para
            ])
            attr.append(seg)
        }
        skip(2)
        let boxes = breakLines(attr, width: contentWidth - 20)
        for box in boxes {
            let h = box.ascent + box.descent + box.leading + 4
            if yTop + h > page.height - margin { newPage() }
            let rect = CGRect(x: margin, y: page.height - (yTop + h), width: contentWidth, height: h)
            ctx.setFillColor(NSColor(calibratedWhite: 0.965, alpha: 1).cgColor)
            ctx.fill(rect)
            ctx.setStrokeColor(NSColor(calibratedWhite: 0.91, alpha: 1).cgColor)
            ctx.setLineWidth(0.6)
            ctx.stroke(rect)
            drawLine(box, x: margin + 10, top: yTop + 2)
            yTop += h
        }
        skip(12)
    }

    func drawRule() {
        skip(8)
        ensureSpace(8)
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.88, alpha: 1).cgColor)
        ctx.setLineWidth(0.8)
        ctx.move(to: CGPoint(x: margin, y: page.height - yTop))
        ctx.addLine(to: CGPoint(x: margin + contentWidth, y: page.height - yTop))
        ctx.strokePath()
        skip(12)
    }

    func drawTable(headers: [String], rows: [[String]]) {
        let cols = max(headers.count, rows.map { $0.count }.max() ?? 0)
        guard cols > 0 else { return }
        let colW = contentWidth / CGFloat(cols)
        let pad: CGFloat = 5

        func rowHeight(cells: [String], header: Bool) -> CGFloat {
            var maxH: CGFloat = 18
            for c in 0..<cols {
                let text = c < cells.count ? cells[c] : ""
                let attr = inline(text, size: 10, bold: header)
                let h = measure(attr, width: colW - pad * 2, lineSpacing: 2)
                maxH = max(maxH, h)
            }
            return maxH + pad * 2
        }

        func drawRow(cells: [String], header: Bool, top: CGFloat, height: CGFloat) {
            for c in 0..<cols {
                let x = margin + CGFloat(c) * colW
                let rect = CGRect(x: x, y: page.height - (top + height), width: colW, height: height)
                ctx.setFillColor((header ? NSColor(calibratedRed: 0.92, green: 0.955, blue: 0.99, alpha: 1)
                                           : NSColor.white).cgColor)
                ctx.fill(rect)
                ctx.setStrokeColor(NSColor(calibratedWhite: 0.86, alpha: 1).cgColor)
                ctx.setLineWidth(0.6)
                ctx.stroke(rect)
                let text = c < cells.count ? cells[c] : ""
                let attr = inline(text, size: 10, bold: header)
                let boxes = breakLines(attr, width: colW - pad * 2)
                var yy = top + pad
                for box in boxes {
                    drawLine(box, x: x + pad, top: yy)
                    yy += box.ascent + box.descent + box.leading + 2
                }
            }
        }

        let headerH = rowHeight(cells: headers, header: true)
        ensureSpace(headerH + 24)
        var top = yTop
        drawRow(cells: headers, header: true, top: top, height: headerH)
        top += headerH
        for row in rows {
            let h = rowHeight(cells: row, header: false)
            if top + h > page.height - margin {
                newPage()
                top = yTop
                drawRow(cells: headers, header: true, top: top, height: headerH)
                top += headerH
            }
            drawRow(cells: row, header: false, top: top, height: h)
            top += h
        }
        yTop = top + 12
    }
}
