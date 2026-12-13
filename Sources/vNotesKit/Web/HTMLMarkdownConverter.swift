import Foundation

/// One page converted to Markdown, plus the pictures it points at.
struct HTMLMarkdownResult: Equatable, Sendable {
    let markdown: String
    let imageURLs: [URL]
}

/// Turns the article part of an HTML page into Markdown.
///
/// It is deliberately small and dependency-free. It handles the tags article
/// pages use and drops navigation, scripts, forms, and other chrome. It never
/// renders, executes, or fetches anything.
enum HTMLMarkdownConverter {
    /// More pictures than this in one page is unusual, and each one is a
    /// download. The rest stay as links.
    static let maxImageURLs = 40

    static func convert(html: String, baseURL: URL) -> HTMLMarkdownResult {
        let base = baseHref(in: html)
            .flatMap { URL(string: $0, relativeTo: baseURL)?.absoluteURL }
            ?? baseURL

        var cleaned = html
        cleaned = removing("<!--.*?-->", from: cleaned, dotMatches: true)
        cleaned = removing("<head\\b[^>]*>.*?</head>", from: cleaned, dotMatches: true)
        cleaned = removing("<(script|style|noscript|svg|iframe|template|form|button|select|textarea|canvas|object|embed|video|audio)\\b[^>]*>.*?</\\1>",
                           from: cleaned,
                           dotMatches: true)
        cleaned = removing("<(nav|aside|footer)\\b[^>]*>.*?</\\1>",
                           from: cleaned,
                           dotMatches: true)

        var builder = MarkdownBuilder(baseURL: base)
        builder.run(ReadableTextExtractor.contentRegion(cleaned))
        return builder.result()
    }

    // MARK: - Page helpers

    private static func baseHref(in html: String) -> String? {
        firstMatch("<base\\b[^>]*href\\s*=\\s*[\"']([^\"']+)[\"']", in: html)
            .map(ReadableTextExtractor.decodeEntities)
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern,
                                                   options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return nil
        }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text,
                                           range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1,
              match.range(at: 1).location != NSNotFound else { return nil }
        return ns.substring(with: match.range(at: 1))
    }

    private static func removing(_ pattern: String,
                                 from text: String,
                                 dotMatches: Bool = false) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: dotMatches ? [.caseInsensitive, .dotMatchesLineSeparators] : [.caseInsensitive]
        ) else { return text }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
    }

    private static func parseAttributes(_ text: String) -> [String: String] {
        guard let regex = try? NSRegularExpression(
            pattern: "([A-Za-z_:][-A-Za-z0-9_:.]*)\\s*=\\s*[\"']([^\"']*)[\"']",
            options: [.caseInsensitive]
        ) else { return [:] }

        var result: [String: String] = [:]
        let ns = text as NSString
        regex.enumerateMatches(in: text,
                               range: NSRange(location: 0, length: ns.length)) { match, _, _ in
            guard let match, match.numberOfRanges == 3 else { return }
            let key = ns.substring(with: match.range(at: 1)).lowercased()
            let value = ReadableTextExtractor.decodeEntities(ns.substring(with: match.range(at: 2)))
            result[key] = value
        }
        return result
    }

    private static func markdownURL(_ url: URL) -> String {
        url.absoluteString
            .replacingOccurrences(of: " ", with: "%20")
            .replacingOccurrences(of: "(", with: "%28")
            .replacingOccurrences(of: ")", with: "%29")
    }

    // MARK: - Builder

    private struct MarkdownBuilder {
        let baseURL: URL
        private var lines: [String] = []
        private var line = ""
        private var listStack: [ListFrame] = []
        private var quoteDepth = 0
        private var anchors: [String] = []
        private var inPre = false
        private var preText = ""
        private var preLanguage = ""
        private var table: TableState?
        private var imageURLs: [URL] = []

        private struct ListFrame {
            var ordered: Bool
            var next: Int
        }

        private struct TableState {
            var rows: [[String]] = []
            var row: [String]?
            var cell: String?
        }

        init(baseURL: URL) {
            self.baseURL = baseURL
        }

        mutating func run(_ html: String) {
            var index = html.startIndex
            while index < html.endIndex {
                if inPre {
                    if let close = html.range(of: "</pre",
                                              options: .caseInsensitive,
                                              range: index..<html.endIndex) {
                        preText += String(html[index..<close.lowerBound])
                        if let gt = html[close.lowerBound...].firstIndex(of: ">") {
                            index = html.index(after: gt)
                        } else {
                            index = html.endIndex
                        }
                        finishPre()
                    } else {
                        preText += String(html[index...])
                        index = html.endIndex
                    }
                    continue
                }

                guard let lt = html[index...].firstIndex(of: "<") else {
                    appendText(String(html[index...]))
                    break
                }
                if lt > index {
                    appendText(String(html[index..<lt]))
                }
                guard let gt = html[lt...].firstIndex(of: ">") else {
                    appendText(String(html[lt...]))
                    break
                }
                let rawTag = String(html[html.index(after: lt)..<gt])
                index = html.index(after: gt)
                handle(rawTag)
            }
            flushLine()
        }

        mutating func result() -> HTMLMarkdownResult {
            flushLine()
            var text = lines.joined(separator: "\n")
            text = text.replacingOccurrences(of: "\n{3,}",
                                             with: "\n\n",
                                             options: .regularExpression)
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return HTMLMarkdownResult(markdown: text, imageURLs: imageURLs)
        }

        // MARK: Tags

        private mutating func handle(_ rawTag: String) {
            var tag = rawTag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !tag.isEmpty, !tag.hasPrefix("!") else { return }

            let closing = tag.hasPrefix("/")
            if closing { tag.removeFirst() }
            if tag.hasSuffix("/") { tag.removeLast() }
            tag = tag.trimmingCharacters(in: .whitespacesAndNewlines)

            let name = tag.prefix { !$0.isWhitespace }.lowercased()
            guard !name.isEmpty else { return }
            let attributes = HTMLMarkdownConverter.parseAttributes(String(tag.dropFirst(name.count)))

            if name == "table" {
                if closing {
                    finishTable()
                } else {
                    flushLine()
                    table = TableState()
                }
                return
            }

            if table != nil {
                switch name {
                case "tr":
                    if closing { finishRow() } else { startRow() }
                case "td", "th":
                    if closing { finishCell() } else { table?.cell = "" }
                case "br":
                    if !closing {
                        if var current = table, current.cell != nil {
                            current.cell = (current.cell ?? "") + " "
                            table = current
                        }
                    }
                default:
                    break
                }
                return
            }

            switch name {
            case "h1", "h2", "h3", "h4", "h5", "h6":
                if closing {
                    flushLine()
                } else {
                    flushLine()
                    let level = min(max(Int(name.dropFirst()) ?? 1, 1), 6)
                    line = String(repeating: "#", count: level) + " "
                }

            case "p", "div", "section", "article", "main", "header", "figure",
                 "figcaption", "address", "details", "summary", "dl", "dt", "dd":
                if closing {
                    if listStack.isEmpty { flushLine() }
                } else if listStack.isEmpty {
                    flushLine()
                }

            case "li":
                if closing {
                    flushLine()
                } else {
                    startListItem()
                }

            case "ul", "ol":
                flushLine()
                if closing {
                    if !listStack.isEmpty { listStack.removeLast() }
                } else {
                    listStack.append(ListFrame(ordered: name == "ol", next: 1))
                }

            case "blockquote":
                flushLine()
                quoteDepth = max(0, quoteDepth + (closing ? -1 : 1))

            case "pre":
                if closing {
                    finishPre()
                } else {
                    flushLine()
                    inPre = true
                    preText = ""
                    preLanguage = attributes["class"]?
                        .split(separator: " ")
                        .first { $0.hasPrefix("language-") }
                        .map { String($0.dropFirst("language-".count)) }
                        ?? ""
                }

            case "br":
                if !closing { hardBreak() }

            case "hr":
                flushLine()
                lines.append("---")

            case "strong", "b":
                appendMarker("**")

            case "em", "i":
                appendMarker("*")

            case "del", "s", "strike":
                appendMarker("~~")

            case "code":
                appendMarker("`")

            case "a":
                if closing {
                    closeLink()
                } else {
                    openLink(attributes)
                }

            case "img":
                appendImage(attributes)

            default:
                break
            }
        }

        // MARK: Lines

        private mutating func flushLine() {
            var content = line.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
            line = ""
            guard !content.isEmpty else { return }
            if quoteDepth > 0 {
                content = String(repeating: "> ", count: quoteDepth) + content
            }
            lines.append(content)
        }

        private mutating func hardBreak() {
            line = line.trimmingCharacters(in: .whitespaces)
            line += "  "
            flushLine()
        }

        private mutating func startListItem() {
            flushLine()
            let depth = max(0, listStack.count - 1)
            var marker = "-"
            if let index = listStack.indices.last {
                marker = listStack[index].ordered ? "\(listStack[index].next)." : "-"
                listStack[index].next += 1
            }
            line = String(repeating: "  ", count: depth) + marker + " "
        }

        // MARK: Inline

        private mutating func appendText(_ raw: String) {
            guard !raw.isEmpty else { return }
            if inPre {
                preText += raw
                return
            }

            var text = ReadableTextExtractor.decodeEntities(raw)
            text = text.replacingOccurrences(of: "\\s+",
                                             with: " ",
                                             options: .regularExpression)

            if var current = table, current.cell != nil {
                current.cell = (current.cell ?? "") + text
                table = current
                return
            }

            if line.isEmpty || line.hasSuffix(" ") {
                text = String(text.drop { $0 == " " })
            }
            line += escape(text)
        }

        private mutating func appendMarker(_ marker: String) {
            guard table == nil else { return }
            line += marker
        }

        private mutating func openLink(_ attributes: [String: String]) {
            guard let href = attributes["href"],
                  let url = resolvedURL(href),
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" || scheme == "mailto" else {
                anchors.append("")
                line += "["
                return
            }
            anchors.append(HTMLMarkdownConverter.markdownURL(url))
            line += "["
        }

        private mutating func closeLink() {
            let target = anchors.popLast() ?? ""
            if target.isEmpty {
                line += "]"
            } else {
                line += "](\(target))"
            }
        }

        private mutating func appendImage(_ attributes: [String: String]) {
            guard table == nil,
                  let src = attributes["src"],
                  let url = resolvedURL(src),
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else { return }

            let alt = (attributes["alt"] ?? "")
                .replacingOccurrences(of: "[", with: "")
                .replacingOccurrences(of: "]", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if imageURLs.count < HTMLMarkdownConverter.maxImageURLs {
                imageURLs.append(url)
            }
            line += "![\(alt)](\(HTMLMarkdownConverter.markdownURL(url)))"
        }

        private func resolvedURL(_ raw: String) -> URL? {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { return nil }
            return URL(string: trimmed, relativeTo: baseURL)?.absoluteURL
        }

        private func escape(_ text: String) -> String {
            var out = ""
            out.reserveCapacity(text.count)
            for character in text {
                switch character {
                case "\\", "`", "[", "]":
                    out.append("\\")
                    out.append(character)
                default:
                    out.append(character)
                }
            }
            return out
        }

        // MARK: Code

        private mutating func finishPre() {
            guard inPre else { return }
            inPre = false
            var code = preText
            if preLanguage.isEmpty,
               let language = HTMLMarkdownConverter.firstMatch(
                   "<code[^>]*class\\s*=\\s*[\"'][^\"']*language-([A-Za-z0-9_+-]+)",
                   in: preText
               ) {
                preLanguage = language
            }
            code = code.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            code = ReadableTextExtractor.decodeEntities(code)
            code = code.replacingOccurrences(of: "\r\n", with: "\n")
            code = code.trimmingCharacters(in: .newlines)
            preText = ""

            guard !code.isEmpty else {
                preLanguage = ""
                return
            }
            flushLine()
            lines.append("```" + preLanguage)
            lines.append(contentsOf: code.components(separatedBy: "\n"))
            lines.append("```")
            preLanguage = ""
        }

        // MARK: Tables

        private mutating func startRow() {
            guard var current = table else { return }
            if current.row == nil { current.row = [] }
            table = current
        }

        private mutating func finishCell() {
            guard var current = table else { return }
            let text = (current.cell ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if current.row == nil { current.row = [] }
            current.row?.append(text)
            current.cell = nil
            table = current
        }

        private mutating func finishRow() {
            guard var current = table else { return }
            if let row = current.row, !row.isEmpty {
                current.rows.append(row)
            }
            current.row = nil
            table = current
        }

        private mutating func finishTable() {
            guard let current = table else { return }
            table = nil
            var rows = current.rows
            if let row = current.row, !row.isEmpty { rows.append(row) }
            guard !rows.isEmpty else { return }
            let columns = rows.map(\.count).max() ?? 0
            guard columns > 0 else { return }

            func rowLine(_ cells: [String]) -> String {
                var padded = cells
                if padded.count < columns {
                    padded += Array(repeating: "", count: columns - padded.count)
                }
                let values = padded.map { cell -> String in
                    let clean = cell
                        .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                        .replacingOccurrences(of: "|", with: "\\|")
                        .trimmingCharacters(in: .whitespaces)
                    return clean.isEmpty ? " " : clean
                }
                return "| " + values.joined(separator: " | ") + " |"
            }

            flushLine()
            lines.append(rowLine(rows[0]))
            lines.append("| " + Array(repeating: "---", count: columns).joined(separator: " | ") + " |")
            for row in rows.dropFirst() {
                lines.append(rowLine(row))
            }
        }
    }
}
