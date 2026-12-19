import Foundation

// MARK: - Inline model

struct MDRun {
    var text: String
    var bold = false
    var italic = false
    var code = false
    var strike = false
    var link: String? = nil
}

enum MDInline {
    /// 行内解析：**粗体** / *斜体* / `代码` / ~~删除线~~ / [链接](url) / ![图片](url)
    static func parse(_ input: String) -> [MDRun] {
        parse(input, base: MDRun(text: ""))
    }

    private static func parse(_ input: String, base: MDRun) -> [MDRun] {
        let chars = Array(input)
        var runs: [MDRun] = []
        var buffer = ""
        var i = 0

        func flush() {
            guard !buffer.isEmpty else { return }
            var r = base
            r.text = buffer
            runs.append(r)
            buffer = ""
        }

        func isAlnum(_ c: Character) -> Bool { c.isLetter || c.isNumber }

        func findClosing(_ marker: String, from start: Int) -> Int? {
            let m = Array(marker)
            guard !m.isEmpty else { return nil }
            var j = start
            while j + m.count <= chars.count {
                if chars[j] == "\\" { j += 2; continue }
                if Array(chars[j..<(j + m.count)]) == m {
                    return j
                }
                j += 1
            }
            return nil
        }

        func parenLink(bracketStart: Int) -> (label: String, url: String, end: Int)? {
            // chars[bracketStart] == "["
            var j = bracketStart + 1
            var depth = 1
            while j < chars.count {
                if chars[j] == "\\" { j += 2; continue }
                if chars[j] == "[" { depth += 1 }
                if chars[j] == "]" {
                    depth -= 1
                    if depth == 0 { break }
                }
                j += 1
            }
            guard j < chars.count, chars[j] == "]", j + 1 < chars.count, chars[j + 1] == "(" else { return nil }
            let label = String(chars[(bracketStart + 1)..<j])
            var k = j + 2
            var paren = 1
            while k < chars.count {
                if chars[k] == "(" { paren += 1 }
                if chars[k] == ")" {
                    paren -= 1
                    if paren == 0 { break }
                }
                k += 1
            }
            guard k < chars.count, chars[k] == ")" else { return nil }
            var raw = String(chars[(j + 2)..<k]).trimmingCharacters(in: .whitespacesAndNewlines)
            // drop optional title
            if let sp = raw.firstIndex(where: { $0 == " " || $0 == "\t" }) {
                raw = String(raw[..<sp])
            }
            raw = raw.trimmingCharacters(in: CharacterSet(charactersIn: "<>"))
            return (label, raw, k + 1)
        }

        while i < chars.count {
            let c = chars[i]

            // backslash escape
            if c == "\\", i + 1 < chars.count {
                buffer.append(chars[i + 1])
                i += 2
                continue
            }

            // inline code
            if c == "`" {
                var n = 0
                while i + n < chars.count, chars[i + n] == "`", n < 3 { n += 1 }
                let marker = String(repeating: "`", count: n)
                if let close = findClosing(marker, from: i + n), close > i + n {
                    flush()
                    var r = base
                    var content = String(chars[(i + n)..<close])
                    if content.hasPrefix(" ") && content.hasSuffix(" ") && content.count > 2 {
                        content = String(content.dropFirst().dropLast())
                    }
                    r.text = content
                    r.code = true
                    r.bold = false
                    r.italic = false
                    r.strike = false
                    runs.append(r)
                    i = close + n
                    continue
                }
            }

            // image
            if c == "!", i + 1 < chars.count, chars[i + 1] == "[" {
                if let link = parenLink(bracketStart: i + 1) {
                    flush()
                    var r = base
                    r.text = "[图片：\(link.label)]"
                    r.italic = true
                    r.link = link.url
                    runs.append(r)
                    i = link.end
                    continue
                }
            }

            // link
            if c == "[" {
                if let link = parenLink(bracketStart: i) {
                    flush()
                    var st = base
                    st.link = link.url
                    runs.append(contentsOf: parse(link.label, base: st))
                    i = link.end
                    continue
                }
            }

            // emphasis / strike
            if c == "*" || c == "_" || c == "~" {
                var n = 0
                let maxN = (c == "~") ? 2 : 3
                while i + n < chars.count, chars[i + n] == c, n < maxN { n += 1 }
                // underscores inside words stay literal
                let intraword = (c == "_" && i > 0 && isAlnum(chars[i - 1]))
                if n >= 1, !intraword {
                    let marker = String(repeating: c, count: n)
                    if let close = findClosing(marker, from: i + n), close > i + n {
                        flush()
                        var st = base
                        if c == "~" {
                            st.strike.toggle()
                        } else if n == 1 {
                            st.italic.toggle()
                        } else if n == 2 {
                            st.bold.toggle()
                        } else {
                            st.bold.toggle()
                            st.italic.toggle()
                        }
                        runs.append(contentsOf: parse(String(chars[(i + n)..<close]), base: st))
                        i = close + n
                        continue
                    }
                }
            }

            buffer.append(c)
            i += 1
        }
        flush()
        return runs
    }
}

// MARK: - Block model

enum MDBlock: Equatable {
    case heading(Int, String)
    case paragraph(String)
    case list(ordered: Bool, items: [String])
    case quote(String)
    case code(language: String, text: String)
    case table(headers: [String], rows: [[String]])
    case rule
}

enum MDParser {
    static func parse(_ markdown: String) -> [MDBlock] {
        let normalized = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\t", with: "    ")
        let lines = normalized.components(separatedBy: "\n")
        var blocks: [MDBlock] = []
        var i = 0

        func isBlank(_ s: String) -> Bool {
            s.trimmingCharacters(in: .whitespaces).isEmpty
        }

        func isHR(_ s: String) -> Bool {
            let t = s.trimmingCharacters(in: .whitespaces)
            guard t.count >= 3, let f = t.first, f == "-" || f == "*" || f == "_" else { return false }
            return t.allSatisfy { $0 == f || $0 == " " }
        }

        func heading(_ s: String) -> (Int, String)? {
            var idx = s.startIndex
            var lead = 0
            while idx < s.endIndex, s[idx] == " ", lead < 4 {
                idx = s.index(after: idx)
                lead += 1
            }
            guard lead <= 3 else { return nil }
            var n = 0
            var j = idx
            while j < s.endIndex, s[j] == "#", n < 7 {
                j = s.index(after: j)
                n += 1
            }
            guard n >= 1, n <= 6 else { return nil }
            if j < s.endIndex, s[j] != " " { return nil }
            var content = String(s[j...]).trimmingCharacters(in: .whitespaces)
            while content.hasSuffix("#") { content.removeLast() }
            content = content.trimmingCharacters(in: .whitespaces)
            return (n, content)
        }

        func fenceStart(_ s: String) -> (marker: String, language: String)? {
            let t = s.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("```") || t.hasPrefix("~~~") else { return nil }
            let ch = String(t.prefix(3))
            let rest = t.dropFirst(3).trimmingCharacters(in: .whitespaces)
            let lang = rest.split(separator: " ").first.map(String.init) ?? ""
            return (ch, lang)
        }

        func listItem(_ s: String) -> (ordered: Bool, indent: Int, text: String)? {
            var idx = s.startIndex
            var indent = 0
            while idx < s.endIndex, s[idx] == " " { indent += 1; idx = s.index(after: idx) }
            guard idx < s.endIndex else { return nil }
            let rest = s[idx...]
            for marker in ["- ", "* ", "+ "] {
                if rest.hasPrefix(marker) {
                    return (false, indent, String(rest.dropFirst(marker.count)))
                }
            }
            // ordered: digits followed by . or ) and a space
            var j = rest.startIndex
            var digits = 0
            while j < rest.endIndex, rest[j].isNumber, digits < 4 {
                j = rest.index(after: j)
                digits += 1
            }
            guard digits > 0, j < rest.endIndex, rest[j] == "." || rest[j] == ")" else { return nil }
            let after = rest.index(after: j)
            guard after < rest.endIndex, rest[after] == " " else { return nil }
            return (true, indent, String(rest[rest.index(after: after)...]))
        }

        func splitRow(_ s: String) -> [String] {
            var t = s.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("|") { t.removeFirst() }
            if t.hasSuffix("|") { t.removeLast() }
            return t.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        }

        func isTableSeparator(_ s: String) -> Bool {
            guard s.contains("|") || s.contains("-") else { return false }
            let cells = splitRow(s)
            guard !cells.isEmpty else { return false }
            for c in cells {
                let t = c.trimmingCharacters(in: CharacterSet(charactersIn: ": "))
                guard t.count >= 2, t.allSatisfy({ $0 == "-" }) else { return false }
            }
            return true
        }

        func isTableAt(_ idx: Int) -> Bool {
            guard idx + 1 < lines.count else { return false }
            return lines[idx].contains("|") && isTableSeparator(lines[idx + 1])
        }

        func quoteLine(_ s: String) -> String? {
            let t = s.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix(">") else { return nil }
            var r = String(t.dropFirst())
            if r.hasPrefix(" ") { r.removeFirst() }
            return r
        }

        func startsBlock(_ idx: Int) -> Bool {
            let s = lines[idx]
            if isBlank(s) { return true }
            if heading(s) != nil { return true }
            if fenceStart(s) != nil { return true }
            if isHR(s) { return true }
            if listItem(s) != nil { return true }
            if quoteLine(s) != nil { return true }
            if isTableAt(idx) { return true }
            return false
        }

        func isCJK(_ c: Character) -> Bool {
            guard let scalar = c.unicodeScalars.first else { return false }
            let v = scalar.value
            return (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v)
                || (0x3000...0x303F).contains(v) || (0xFF00...0xFFEF).contains(v)
        }

        func joinLines(_ parts: [String]) -> String {
            var out = ""
            for p in parts {
                let t = p.trimmingCharacters(in: .whitespaces)
                if t.isEmpty { continue }
                if out.isEmpty {
                    out = t
                } else if let l = out.last, let f = t.first, isCJK(l) || isCJK(f) {
                    out += t
                } else {
                    out += " " + t
                }
            }
            return out
        }

        // Skip YAML front matter at the very beginning
        if lines.count > 2, lines[0].trimmingCharacters(in: .whitespaces) == "---" {
            if let end = lines.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) {
                i = end + 1
            }
        }

        while i < lines.count {
            let line = lines[i]
            if isBlank(line) { i += 1; continue }

            // fenced code block
            if let fence = fenceStart(line) {
                var code: [String] = []
                i += 1
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    if t.hasPrefix(fence.marker.prefix(3)) { i += 1; break }
                    code.append(lines[i])
                    i += 1
                }
                blocks.append(.code(language: fence.language, text: code.joined(separator: "\n")))
                continue
            }

            // heading
            if let (level, content) = heading(line) {
                blocks.append(.heading(level, content))
                i += 1
                continue
            }

            // horizontal rule
            if isHR(line) {
                blocks.append(.rule)
                i += 1
                continue
            }

            // blockquote
            if quoteLine(line) != nil {
                var parts: [String] = []
                while i < lines.count, let q = quoteLine(lines[i]) {
                    parts.append(q)
                    i += 1
                }
                blocks.append(.quote(parts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)))
                continue
            }

            // table
            if isTableAt(i) {
                let headers = splitRow(lines[i])
                var rows: [[String]] = []
                i += 2
                while i < lines.count, !isBlank(lines[i]), lines[i].contains("|") {
                    rows.append(splitRow(lines[i]))
                    i += 1
                }
                blocks.append(.table(headers: headers, rows: rows))
                continue
            }

            // list
            if let first = listItem(line) {
                let ordered = first.ordered
                var items: [String] = []
                while i < lines.count {
                    if isBlank(lines[i]) { break }
                    guard let item = listItem(lines[i]) else { break }
                    if item.ordered != ordered { break }
                    let nested = item.indent >= 2 && !ordered
                    items.append((nested ? "· " : "") + item.text)
                    i += 1
                }
                blocks.append(.list(ordered: ordered, items: items))
                continue
            }

            // paragraph
            var parts: [String] = []
            while i < lines.count, !startsBlock(i) {
                parts.append(lines[i])
                i += 1
            }
            if parts.isEmpty {
                // safety: consume the current line to avoid an infinite loop
                parts.append(lines[i])
                i += 1
            }
            blocks.append(.paragraph(joinLines(parts)))
        }
        return blocks
    }
}

// MARK: - HTML rendering

enum MarkdownHTML {
    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func runsHTML(_ text: String) -> String {
        MDInline.parse(text).map { r in
            var s = escape(r.text)
            if r.code { s = "<code>\(s)</code>" }
            if r.bold { s = "<strong>\(s)</strong>" }
            if r.italic { s = "<em>\(s)</em>" }
            if r.strike { s = "<del>\(s)</del>" }
            if let link = r.link, !link.isEmpty {
                s = "<a href=\"\(escape(link))\">\(s)</a>"
            }
            return s
        }.joined()
    }

    static func bodyHTML(_ markdown: String) -> String {
        let blocks = MDParser.parse(markdown)
        var html: [String] = []
        for b in blocks {
            switch b {
            case .heading(let level, let text):
                html.append("<h\(level)>\(runsHTML(text))</h\(level)>")
            case .paragraph(let text):
                html.append("<p>\(runsHTML(text))</p>")
            case .list(let ordered, let items):
                let tag = ordered ? "ol" : "ul"
                var lis: [String] = []
                for item in items {
                    var t = item
                    if t.hasPrefix("[ ] ") || t.hasPrefix("[x] ") || t.hasPrefix("[X] ") {
                        let checked = !t.hasPrefix("[ ] ")
                        t = String(t.dropFirst(4))
                        lis.append("<li class=\"task\"><span class=\"task-box\">\(checked ? "☑" : "☐")</span>\(runsHTML(t))</li>")
                    } else {
                        lis.append("<li>\(runsHTML(t))</li>")
                    }
                }
                html.append("<\(tag)>\(lis.joined())</\(tag)>")
            case .quote(let text):
                let paras = text.components(separatedBy: "\n")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                    .map { "<p>\(runsHTML($0))</p>" }
                    .joined()
                html.append("<blockquote>\(paras)</blockquote>")
            case .code(let language, let code):
                let cls = language.isEmpty ? "" : " class=\"language-\(escape(language))\""
                html.append("<pre><code\(cls)>\(escape(code))</code></pre>")
            case .table(let headers, let rows):
                var t = "<table><thead><tr>"
                for h in headers { t += "<th>\(runsHTML(h))</th>" }
                t += "</tr></thead><tbody>"
                for row in rows {
                    t += "<tr>"
                    for cell in row { t += "<td>\(runsHTML(cell))</td>" }
                    t += "</tr>"
                }
                t += "</tbody></table>"
                html.append(t)
            case .rule:
                html.append("<hr>")
            }
        }
        return html.joined(separator: "\n")
    }

    static func document(from markdown: String, title: String) -> String {
        """
        <!DOCTYPE html>
        <html lang="zh-CN">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(escape(title))</title>
        <style>
        :root { color-scheme: light; }
        * { box-sizing: border-box; }
        html, body { margin: 0; padding: 0; background: #ffffff; }
        body { font-family: -apple-system, BlinkMacSystemFont, "PingFang SC", "Hiragino Sans GB", "Helvetica Neue", Arial, sans-serif; color: #1d1d1f; font-size: 15px; line-height: 1.75; -webkit-font-smoothing: antialiased; }
        .md-body { padding: 34px 42px 60px; max-width: 860px; margin: 0 auto; }
        h1, h2, h3, h4, h5, h6 { line-height: 1.35; margin: 1.4em 0 0.55em; font-weight: 650; color: #111113; }
        h1 { font-size: 28px; margin-top: 0; padding-bottom: 10px; border-bottom: 1px solid #ececf0; }
        h2 { font-size: 22px; }
        h3 { font-size: 18px; }
        h4 { font-size: 16px; }
        h5 { font-size: 14.5px; }
        h6 { font-size: 13.5px; color: #6e6e73; }
        p { margin: 0 0 1em; }
        a { color: #0071e3; text-decoration: none; }
        strong { font-weight: 650; }
        em { font-style: italic; }
        del { color: #8a8a90; }
        code { font-family: "SF Mono", Menlo, Consolas, monospace; font-size: 0.88em; background: #f2f3f5; padding: 2px 5px; border-radius: 4px; color: #1d1d1f; }
        pre { background: #f6f7f9; border: 1px solid #e8e9ed; border-radius: 10px; padding: 14px 16px; margin: 0 0 1.2em; white-space: pre-wrap; word-break: break-word; }
        pre code { background: none; padding: 0; font-size: 12.5px; line-height: 1.65; white-space: pre-wrap; }
        blockquote { margin: 0 0 1.2em; padding: 10px 16px; background: #f7f9fc; border-left: 3px solid #4c9aff; color: #4a4a52; border-radius: 0 8px 8px 0; }
        blockquote p { margin: 0; }
        ul, ol { margin: 0 0 1.1em; padding-left: 1.6em; }
        li { margin: 0.28em 0; }
        li.task { list-style: none; margin-left: -1.4em; }
        .task-box { display: inline-block; width: 1.25em; color: #0071e3; }
        hr { border: none; border-top: 1px solid #e6e6ea; margin: 1.8em 0; }
        table { border-collapse: collapse; width: 100%; margin: 0 0 1.3em; font-size: 14px; }
        th, td { border: 1px solid #e3e4e8; padding: 8px 12px; text-align: left; vertical-align: top; }
        th { background: #f6f8fb; font-weight: 600; }
        tbody tr:nth-child(even) td { background: #fbfcfd; }
        img { max-width: 100%; border-radius: 8px; }
        @page { size: A4; margin: 16mm 14mm; }
        @media print {
          html, body { background: #ffffff; }
          .md-body { padding: 0; max-width: none; }
          pre, blockquote, table { page-break-inside: avoid; }
          h1, h2, h3, h4 { page-break-after: avoid; }
        }
        </style>
        </head>
        <body>
        <article class="md-body">
        \(bodyHTML(markdown))
        </article>
        </body>
        </html>
        """
    }
}
