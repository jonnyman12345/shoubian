import Foundation

enum MarkdownDocxError: LocalizedError {
    case zipFailed(String)

    var errorDescription: String? {
        switch self {
        case .zipFailed(let msg): return "Word 导出失败：\(msg)"
        }
    }
}

/// Minimal OOXML (.docx) writer for Markdown documents. No third-party dependency:
/// build the package files in a temp folder and zip them with `/usr/bin/zip`.
enum MarkdownDocx {
    static func build(markdown: String, title: String = "文档") throws -> Data {
        let blocks = MDParser.parse(markdown)
        let body = bodyXML(blocks)
        let documentXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><w:body>\(body)<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/></w:sectPr></w:body></w:document>
        """
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("shoubian-docx-\(UUID().uuidString)", isDirectory: true)
        let wordDir = dir.appendingPathComponent("word", isDirectory: true)
        let relsDir = dir.appendingPathComponent("_rels", isDirectory: true)
        let wordRelsDir = wordDir.appendingPathComponent("_rels", isDirectory: true)
        let fm = FileManager.default
        defer { try? fm.removeItem(at: dir) }
        try fm.createDirectory(at: wordRelsDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: relsDir, withIntermediateDirectories: true)

        try contentTypes.write(to: dir.appendingPathComponent("[Content_Types].xml"), atomically: true, encoding: .utf8)
        try rootRels.write(to: relsDir.appendingPathComponent(".rels"), atomically: true, encoding: .utf8)
        try documentXML.write(to: wordDir.appendingPathComponent("document.xml"), atomically: true, encoding: .utf8)
        try stylesXML.write(to: wordDir.appendingPathComponent("styles.xml"), atomically: true, encoding: .utf8)
        try docRels.write(to: wordRelsDir.appendingPathComponent("document.xml.rels"), atomically: true, encoding: .utf8)

        let out = dir.appendingPathComponent("out.docx")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        p.arguments = ["-X", "-q", "-r", out.path, ".", "-x", "out.docx"]
        p.currentDirectoryURL = dir
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        try p.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0, let zipData = try? Data(contentsOf: out), !zipData.isEmpty else {
            let msg = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "zip error"
            throw MarkdownDocxError.zipFailed(msg)
        }
        return zipData
    }

    // MARK: XML helpers

    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private static func runXML(_ run: MDRun, forceBold: Bool = false, extraSize: Int? = nil) -> String {
        let bold = run.bold || forceBold
        var rPr = ""
        if run.code {
            rPr += "<w:rFonts w:ascii=\"Menlo\" w:hAnsi=\"Menlo\" w:eastAsia=\"PingFang SC\" w:cs=\"Menlo\"/>"
        }
        if bold { rPr += "<w:b/><w:bCs/>" }
        if run.italic { rPr += "<w:i/><w:iCs/>" }
        if run.strike { rPr += "<w:strike/>" }
        if let link = run.link, !link.isEmpty {
            rPr += "<w:color w:val=\"0A66C2\"/>"
        } else if run.code {
            rPr += "<w:color w:val=\"24292F\"/>"
        }
        if let size = extraSize {
            rPr += "<w:sz w:val=\"\(size)\"/><w:szCs w:val=\"\(size)\"/>"
        }
        if let link = run.link, !link.isEmpty, !run.code {
            rPr += "<w:u w:val=\"single\"/>"
        }
        if run.code {
            rPr += "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"F1F3F5\"/>"
        }
        let props = rPr.isEmpty ? "" : "<w:rPr>\(rPr)</w:rPr>"
        let pieces = run.text.components(separatedBy: "\n")
        var textXML = ""
        for (idx, piece) in pieces.enumerated() {
            if idx > 0 { textXML += "<w:br/>" }
            textXML += "<w:t xml:space=\"preserve\">\(esc(piece))</w:t>"
        }
        return "<w:r>\(props)\(textXML)</w:r>"
    }

    private static func runsXML(_ text: String, forceBold: Bool = false, extraSize: Int? = nil) -> String {
        MDInline.parse(text).map { runXML($0, forceBold: forceBold, extraSize: extraSize) }.joined()
    }

    private static func paragraph(_ inner: String, pPr: String = "") -> String {
        let props = pPr.isEmpty ? "" : "<w:pPr>\(pPr)</w:pPr>"
        return "<w:p>\(props)\(inner)</w:p>"
    }

    private static func bodyXML(_ blocks: [MDBlock]) -> String {
        var xml = ""
        for block in blocks {
            switch block {
            case .heading(let level, let text):
                let lvl = min(max(level, 1), 6)
                xml += paragraph(runsXML(text), pPr: "<w:pStyle w:val=\"Heading\(lvl)\"/>")
            case .paragraph(let text):
                xml += paragraph(runsXML(text))
            case .list(let ordered, let items):
                for (idx, item) in items.enumerated() {
                    var t = item
                    var prefix = ordered ? "\(idx + 1). " : "• "
                    if t.hasPrefix("[ ] ") || t.hasPrefix("[x] ") || t.hasPrefix("[X] ") {
                        let checked = !t.hasPrefix("[ ] ")
                        t = String(t.dropFirst(4))
                        prefix = checked ? "☑ " : "☐ "
                    }
                    let inner = runXML(MDRun(text: prefix)) + runsXML(t)
                    xml += paragraph(inner, pPr: "<w:ind w:left=\"420\" w:hanging=\"240\"/><w:spacing w:after=\"80\" w:line=\"320\" w:lineRule=\"auto\"/>")
                }
            case .quote(let text):
                let parts = text.components(separatedBy: "\n")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                if parts.isEmpty {
                    xml += paragraph("", pPr: "<w:pStyle w:val=\"Quote\"/>")
                } else {
                    for part in parts {
                        xml += paragraph(runsXML(part), pPr: "<w:pStyle w:val=\"Quote\"/>")
                    }
                }
            case .code(let language, let text):
                _ = language
                let pieces = text.components(separatedBy: "\n")
                var inner = "<w:r><w:rPr><w:rFonts w:ascii=\"Menlo\" w:hAnsi=\"Menlo\" w:eastAsia=\"PingFang SC\"/><w:sz w:val=\"19\"/><w:szCs w:val=\"19\"/></w:rPr>"
                for (idx, piece) in pieces.enumerated() {
                    if idx > 0 { inner += "<w:br/>" }
                    inner += "<w:t xml:space=\"preserve\">\(esc(piece))</w:t>"
                }
                inner += "</w:r>"
                xml += paragraph(inner, pPr: "<w:pStyle w:val=\"CodeBlock\"/>")
            case .table(let headers, let rows):
                xml += tableXML(headers: headers, rows: rows)
            case .rule:
                xml += paragraph("", pPr: "<w:pBdr><w:bottom w:val=\"single\" w:sz=\"6\" w:space=\"1\" w:color=\"D9D9DE\"/></w:pBdr><w:spacing w:before=\"60\" w:after=\"160\"/>")
            }
        }
        return xml
    }

    private static func tableXML(headers: [String], rows: [[String]]) -> String {
        let cols = max(headers.count, rows.map { $0.count }.max() ?? 0)
        guard cols > 0 else { return "" }
        let colWidth = 9026 / cols
        var xml = "<w:tbl><w:tblPr><w:tblW w:w=\"9026\" w:type=\"dxa\"/><w:tblBorders>"
        for edge in ["top", "left", "bottom", "right", "insideH", "insideV"] {
            xml += "<w:\(edge) w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"D7D9E0\"/>"
        }
        xml += "</w:tblBorders><w:tblCellMar><w:left w:w=\"110\" w:type=\"dxa\"/><w:right w:w=\"110\" w:type=\"dxa\"/></w:tblCellMar></w:tblPr><w:tblGrid>"
        for _ in 0..<cols { xml += "<w:gridCol w:w=\"\(colWidth)\"/>" }
        xml += "</w:tblGrid>"

        func cell(_ text: String, header: Bool) -> String {
            let shading = header ? "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"E8F1FB\"/>" : ""
            let cellPr = "<w:tcPr><w:tcW w:w=\"\(colWidth)\" w:type=\"dxa\"/>\(shading)</w:tcPr>"
            let pPr = "<w:spacing w:after=\"40\" w:line=\"280\" w:lineRule=\"auto\"/>"
            return "<w:tc>\(cellPr)\(paragraph(runsXML(text, forceBold: header), pPr: pPr))</w:tc>"
        }

        xml += "<w:tr>"
        for c in 0..<cols {
            xml += cell(c < headers.count ? headers[c] : "", header: true)
        }
        xml += "</w:tr>"
        for row in rows {
            xml += "<w:tr>"
            for c in 0..<cols {
                xml += cell(c < row.count ? row[c] : "", header: false)
            }
            xml += "</w:tr>"
        }
        xml += "</w:tbl>"
        // small spacer paragraph after tables
        xml += paragraph("", pPr: "<w:spacing w:after=\"100\"/>")
        return xml
    }

    // MARK: Package parts

    private static let contentTypes = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/></Types>
    """

    private static let rootRels = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>
    """

    private static let docRels = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>
    """

    private static let stylesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
    <w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Helvetica" w:hAnsi="Helvetica" w:eastAsia="PingFang SC" w:cs="Helvetica"/><w:sz w:val="22"/><w:szCs w:val="22"/><w:color w:val="1D1D1F"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="140" w:line="340" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>
    <w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>
    <w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:keepNext/><w:spacing w:before="60" w:after="200" w:line="300" w:lineRule="auto"/><w:outlineLvl w:val="0"/></w:pPr><w:rPr><w:b/><w:bCs/><w:sz w:val="40"/><w:szCs w:val="40"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="Heading2"><w:name w:val="heading 2"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:keepNext/><w:spacing w:before="320" w:after="140" w:line="300" w:lineRule="auto"/><w:outlineLvl w:val="1"/></w:pPr><w:rPr><w:b/><w:bCs/><w:sz w:val="32"/><w:szCs w:val="32"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="Heading3"><w:name w:val="heading 3"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:keepNext/><w:spacing w:before="260" w:after="120"/><w:outlineLvl w:val="2"/></w:pPr><w:rPr><w:b/><w:bCs/><w:sz w:val="26"/><w:szCs w:val="26"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="Heading4"><w:name w:val="heading 4"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:keepNext/><w:spacing w:before="220" w:after="100"/><w:outlineLvl w:val="3"/></w:pPr><w:rPr><w:b/><w:bCs/><w:sz w:val="24"/><w:szCs w:val="24"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="Heading5"><w:name w:val="heading 5"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:keepNext/><w:spacing w:before="200" w:after="80"/><w:outlineLvl w:val="4"/></w:pPr><w:rPr><w:b/><w:bCs/><w:sz w:val="22"/><w:szCs w:val="22"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="Heading6"><w:name w:val="heading 6"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:keepNext/><w:spacing w:before="180" w:after="80"/><w:outlineLvl w:val="5"/></w:pPr><w:rPr><w:b/><w:bCs/><w:color w:val="6E6E73"/><w:sz w:val="21"/><w:szCs w:val="21"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="Quote"><w:name w:val="Quote"/><w:basedOn w:val="Normal"/><w:pPr><w:pBdr><w:left w:val="single" w:sz="18" w:space="8" w:color="4C9AFF"/></w:pBdr><w:spacing w:before="80" w:after="140" w:line="330" w:lineRule="auto"/><w:ind w:left="300"/></w:pPr><w:rPr><w:i/><w:iCs/><w:color w:val="4A4A52"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="CodeBlock"><w:name w:val="Code Block"/><w:basedOn w:val="Normal"/><w:pPr><w:shd w:val="clear" w:color="auto" w:fill="F6F7F9"/><w:spacing w:before="80" w:after="160" w:line="260" w:lineRule="auto"/><w:ind w:left="120" w:right="120"/></w:pPr><w:rPr><w:rFonts w:ascii="Menlo" w:hAnsi="Menlo" w:eastAsia="PingFang SC"/><w:sz w:val="19"/><w:szCs w:val="19"/></w:rPr></w:style>
    </w:styles>
    """
}
