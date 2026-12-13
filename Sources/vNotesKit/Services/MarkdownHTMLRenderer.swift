import AppKit
import Foundation

/// Renders a note as a standalone, light HTML document.
///
/// The output mirrors the Markdown grammar the preview supports, but uses
/// semantic elements and one embedded stylesheet instead of the preview's
/// attributed-string spans.
public enum MarkdownHTMLRenderer {
    // MARK: - Public API

    public static func render(_ source: String,
                              title: String,
                              baseFont: NSFont,
                              contentWidth: CGFloat?,
                              linkColor: NSColor = .linkColor,
                              assetBaseURL: URL? = nil) -> String {
        let documentTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? NoteTitle.title(in: source, fallback: "Note")
            : title

        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(escape(documentTitle))</title>
        <style>
        \(stylesheet(baseFont: baseFont, contentWidth: contentWidth, linkColor: linkColor))
        </style>
        </head>
        <body>
        <main>
        \(bodyHTML(source, assetBaseURL: assetBaseURL))
        </main>
        </body>
        </html>
        """
    }

    // MARK: - Blocks

    private struct ListItem {
        let text: String
        let ordered: Bool
    }

    private static func bodyHTML(_ source: String, assetBaseURL: URL?) -> String {
        let lines = source.components(separatedBy: "\n")
        var blocks: [String] = []
        var index = 0

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                index += 1
                continue
            }

            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                let fence = String(trimmed.prefix(while: { $0 == "`" || $0 == "~" }))
                let language = String(trimmed.dropFirst(fence.count))
                    .trimmingCharacters(in: .whitespaces)
                var body: [String] = []
                index += 1
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    if candidate.hasPrefix(fence) { index += 1; break }
                    body.append(lines[index])
                    index += 1
                }
                blocks.append(codeBlockHTML(body, language: language))
                continue
            }

            if let parsed = MarkdownTable.table(in: lines, startingAt: index) {
                blocks.append(tableHTML(parsed.table, assetBaseURL: assetBaseURL))
                index += parsed.lineCount
                continue
            }

            if trimmed.hasPrefix("#") {
                let hashes = trimmed.prefix(while: { $0 == "#" }).count
                let text = String(trimmed.dropFirst(hashes))
                    .trimmingCharacters(in: .whitespaces)
                let level = min(hashes, 6)
                blocks.append("<h\(level)>\(inlineHTML(text, assetBaseURL: assetBaseURL))</h\(level)>")
                index += 1
                continue
            }

            if isHorizontalRule(trimmed) {
                blocks.append("<hr>")
                index += 1
                continue
            }

            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    guard candidate.hasPrefix(">") else { break }
                    quoteLines.append(String(candidate.dropFirst())
                        .trimmingCharacters(in: .whitespaces))
                    index += 1
                }
                let quote = inlineHTML(quoteLines.joined(separator: "\n"),
                                       assetBaseURL: assetBaseURL)
                    .replacingOccurrences(of: "\n", with: "<br>\n")
                blocks.append("<blockquote>\n<p>\(quote)</p>\n</blockquote>")
                continue
            }

            if let item = listItem(in: trimmed) {
                var items: [ListItem] = [item]
                let ordered = item.ordered
                var cursor = index + 1
                while cursor < lines.count {
                    let candidate = lines[cursor].trimmingCharacters(in: .whitespaces)
                    guard let next = listItem(in: candidate), next.ordered == ordered else {
                        break
                    }
                    items.append(next)
                    cursor += 1
                }
                index = cursor
                let tag = ordered ? "ol" : "ul"
                let entries = items.map { "<li>\(inlineHTML($0.text, assetBaseURL: assetBaseURL))</li>" }
                    .joined(separator: "\n")
                blocks.append("<\(tag)>\n\(entries)\n</\(tag)>")
                continue
            }

            var paragraph: [String] = []
            while index < lines.count {
                let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                if candidate.isEmpty || candidate.hasPrefix("#") || candidate.hasPrefix(">")
                    || candidate.hasPrefix("```") || candidate.hasPrefix("~~~")
                    || isHorizontalRule(candidate) || listItem(in: candidate) != nil
                    || MarkdownTable.table(in: lines, startingAt: index) != nil {
                    break
                }
                paragraph.append(lines[index])
                index += 1
            }
            let text = inlineHTML(paragraph.joined(separator: "\n"),
                                  assetBaseURL: assetBaseURL)
                .replacingOccurrences(of: "\n", with: "<br>\n")
            blocks.append("<p>\(text)</p>")
        }

        return blocks.joined(separator: "\n")
    }

    private static func codeBlockHTML(_ lines: [String], language: String) -> String {
        let code = escape(lines.joined(separator: "\n"))
        let safeLanguage = language.lowercased().filter {
            $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == "+"
        }
        let languageAttribute = safeLanguage.isEmpty ? "" : " class=\"language-\(safeLanguage)\""
        let label = language.isEmpty
            ? ""
            : "<div class=\"code-language\">\(escape(language.uppercased()))</div>\n"

        return """
        <div class="code-block">
        \(label)<pre><code\(languageAttribute)>\(code)</code></pre>
        </div>
        """
    }

    private static func tableHTML(_ table: MarkdownTable, assetBaseURL: URL?) -> String {
        func cell(_ text: String, tag: String, alignment: MarkdownTable.Alignment) -> String {
            "<\(tag) class=\"align-\(alignmentClass(alignment))\">\(inlineHTML(text, assetBaseURL: assetBaseURL))</\(tag)>"
        }

        let header = (0..<table.columnCount).map {
            cell(table.headers[$0], tag: "th", alignment: table.alignments[$0])
        }.joined()
        let body = table.rows.map { row in
            let cells = (0..<table.columnCount).map {
                cell(row[$0], tag: "td", alignment: table.alignments[$0])
            }.joined()
            return "<tr>\(cells)</tr>"
        }.joined(separator: "\n")

        return """
        <table>
        <thead>
        <tr>\(header)</tr>
        </thead>
        <tbody>
        \(body)
        </tbody>
        </table>
        """
    }

    private static func alignmentClass(_ alignment: MarkdownTable.Alignment) -> String {
        switch alignment {
        case .none, .left: return "left"
        case .center: return "center"
        case .right: return "right"
        }
    }

    private static func listItem(in line: String) -> ListItem? {
        if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("+ ") {
            return ListItem(text: String(line.dropFirst(2)), ordered: false)
        }
        let digits = line.prefix(while: { $0.isNumber })
        if !digits.isEmpty {
            let after = line.dropFirst(digits.count)
            if after.hasPrefix(". ") {
                return ListItem(text: String(after.dropFirst(2)), ordered: true)
            }
        }
        return nil
    }

    private static func isHorizontalRule(_ line: String) -> Bool {
        let stripped = line.replacingOccurrences(of: " ", with: "")
        guard stripped.count >= 3, let marker = stripped.first else { return false }
        guard ["-", "*", "_"].contains(marker) else { return false }
        return stripped.allSatisfy { $0 == marker }
    }

    // MARK: - Inline

    private enum Marker: Int {
        case code, bold, strike, highlight, link, italic, image
    }

    private struct MarkerHit {
        let marker: Marker
        let location: Int
        let length: Int
        var end: Int { location + length }
    }

    private static func inlineHTML(_ text: String, assetBaseURL: URL?) -> String {
        let ns = text as NSString
        var cursor = 0
        var output = ""

        while cursor < ns.length {
            guard let hit = nextMarker(in: ns, from: cursor) else { break }
            output += escape(ns.substring(with: NSRange(location: cursor,
                                                       length: hit.location - cursor)))
            let inner = ns.substring(with: NSRange(location: hit.location, length: hit.length))

            switch hit.marker {
            case .code:
                let code = String(inner.dropFirst().dropLast())
                output += "<code>\(escape(code))</code>"
            case .bold:
                output += "<strong>\(inlineHTML(String(inner.dropFirst(2).dropLast(2)), assetBaseURL: assetBaseURL))</strong>"
            case .strike:
                output += "<del>\(inlineHTML(String(inner.dropFirst(2).dropLast(2)), assetBaseURL: assetBaseURL))</del>"
            case .highlight:
                output += "<mark>\(inlineHTML(String(inner.dropFirst(2).dropLast(2)), assetBaseURL: assetBaseURL))</mark>"
            case .italic:
                output += "<em>\(inlineHTML(String(inner.dropFirst().dropLast()), assetBaseURL: assetBaseURL))</em>"
            case .link:
                let raw = String(inner)
                if let title = linkTitle(in: raw), let url = linkURL(in: raw) {
                    output += "<a href=\"\(escape(url.absoluteString))\">\(escape(title))</a>"
                } else if let title = linkTitle(in: raw) {
                    output += escape(title)
                } else {
                    output += escape(raw)
                }
            case .image:
                let raw = String(inner)
                if let parts = MarkdownImage.parts(in: raw),
                   let fileURL = MarkdownImage.fileURL(path: parts.path,
                                                       baseURL: assetBaseURL),
                   let dataURL = MarkdownImage.dataURL(for: fileURL) {
                    output += "<img src=\"\(dataURL)\" alt=\"\(escape(parts.alt))\">"
                } else if MarkdownImage.isRemote(raw),
                          let parts = MarkdownImage.parts(in: raw),
                          let remote = URL(string: parts.path),
                          remote.scheme?.lowercased() == "https" {
                    // The exported page is static, but the link is real. A
                    // browser may load it if the reader clicks and is online.
                    output += "<a class=\"image-placeholder\" href=\"\(escape(remote.absoluteString))\">"
                        + escape(MarkdownImage.placeholderText(for: raw))
                        + "</a>"
                } else {
                    let exists = MarkdownImage.localFileExists(raw,
                                                               baseURL: assetBaseURL)
                    output += "<span class=\"image-placeholder\">"
                        + escape(MarkdownImage.placeholderText(for: raw,
                                                               fileExists: exists))
                        + "</span>"
                }
            }

            cursor = hit.end
        }

        output += escape(ns.substring(from: cursor))
        return output
    }

    /// Finds the earliest inline marker at or after `from`.
    private static func nextMarker(in ns: NSString, from: Int) -> MarkerHit? {
        guard from < ns.length else { return nil }
        let searchRange = NSRange(location: from, length: ns.length - from)
        var candidates: [MarkerHit] = []

        func find(_ needle: String, in range: NSRange) -> NSRange? {
            let result = ns.range(of: needle, options: .literal, range: range)
            return result.location == NSNotFound ? nil : result
        }

        if let open = find("`", in: searchRange),
           let close = find("`", in: NSRange(location: open.location + 1,
                                             length: ns.length - open.location - 1)) {
            candidates.append(MarkerHit(marker: .code,
                                        location: open.location,
                                        length: close.upperBound - open.location))
        }

        if let open = find("**", in: searchRange),
           let close = find("**", in: NSRange(location: open.location + 2,
                                              length: ns.length - open.location - 2)) {
            candidates.append(MarkerHit(marker: .bold,
                                        location: open.location,
                                        length: close.upperBound - open.location))
        }

        if let open = find("~~", in: searchRange),
           let close = find("~~", in: NSRange(location: open.location + 2,
                                              length: ns.length - open.location - 2)) {
            candidates.append(MarkerHit(marker: .strike,
                                        location: open.location,
                                        length: close.upperBound - open.location))
        }

        if let open = find("==", in: searchRange),
           let close = find("==", in: NSRange(location: open.location + 2,
                                              length: ns.length - open.location - 2)),
           close.location > open.location + 2 {
            candidates.append(MarkerHit(marker: .highlight,
                                        location: open.location,
                                        length: close.upperBound - open.location))
        }

        if let open = find("*", in: searchRange),
           open.location + 1 < ns.length,
           ns.character(at: open.location + 1) != 42,
           let close = find("*", in: NSRange(location: open.location + 1,
                                             length: ns.length - open.location - 1)) {
            candidates.append(MarkerHit(marker: .italic,
                                        location: open.location,
                                        length: close.upperBound - open.location))
        }

        if let open = find("[", in: searchRange),
           let close = find("]", in: NSRange(location: open.location + 1,
                                             length: ns.length - open.location - 1)) {
            let parenStart = close.location + 1
            if parenStart < ns.length, ns.character(at: parenStart) == 40,
               let end = find(")", in: NSRange(location: parenStart + 1,
                                               length: ns.length - parenStart - 1)) {
                let isImage = open.location > from
                    && ns.character(at: open.location - 1) == 33
                let marker: Marker = isImage ? .image : .link
                let location = isImage ? open.location - 1 : open.location
                candidates.append(MarkerHit(marker: marker,
                                            location: location,
                                            length: end.upperBound - location))
            }
        }

        return candidates.min { lhs, rhs in
            if lhs.location == rhs.location { return lhs.marker.rawValue < rhs.marker.rawValue }
            return lhs.location < rhs.location
        }
    }

    private static func linkTitle(in raw: String) -> String? {
        guard let open = raw.firstIndex(of: "["), let close = raw.range(of: "](") else {
            return nil
        }
        let title = String(raw[raw.index(after: open)..<close.lowerBound])
        return title.isEmpty ? nil : title
    }

    private static func linkURL(in raw: String) -> URL? {
        guard let open = raw.range(of: "]("),
              let close = raw.range(of: ")", options: .backwards) else { return nil }
        let target = String(raw[open.upperBound..<close.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: target),
              let scheme = url.scheme?.lowercased(),
              ["http", "https", "mailto"].contains(scheme) else { return nil }
        return url
    }

    // MARK: - Escaping and style

    private static func escape(_ text: String) -> String {
        var output = ""
        output.reserveCapacity(text.count)
        for character in text {
            switch character {
            case "&": output += "&amp;"
            case "<": output += "&lt;"
            case ">": output += "&gt;"
            case "\"": output += "&quot;"
            case "'": output += "&#39;"
            default: output.append(character)
            }
        }
        return output
    }

    private static func stylesheet(baseFont: NSFont,
                                   contentWidth: CGFloat?,
                                   linkColor: NSColor) -> String {
        let bodySize = (baseFont.pointSize * 4.0 / 3.0).rounded()
        let headingSizes = (1...6).map { level in
            (MarkdownTypeScale.headingSize(level: level,
                                           basePointSize: baseFont.pointSize) * 4.0 / 3.0)
                .rounded()
        }
        let bodyFamily = baseFont.fontDescriptor.symbolicTraits.contains(.monoSpace)
            ? "ui-monospace, SFMono-Regular, Menlo, monospace"
            : "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', Arial, sans-serif"
        let monospaceFamily = "ui-monospace, SFMono-Regular, Menlo, monospace"
        let measure = contentWidth.map {
            "\(Int(($0 * 4.0 / 3.0).rounded()))px"
        } ?? "none"

        return """
        :root { color-scheme: light; }
        * { box-sizing: border-box; }
        html { background: Canvas; }
        body {
          margin: 0;
          background: Canvas;
          color: CanvasText;
          font-family: \(bodyFamily);
          font-size: \(Int(bodySize))px;
          line-height: 1.6;
          -webkit-font-smoothing: antialiased;
        }
        main {
          max-width: \(measure);
          margin: 0 auto;
          padding: 48px 32px 64px;
        }
        h1, h2, h3, h4, h5, h6 {
          margin: 1.5em 0 0.5em;
          line-height: 1.25;
          font-weight: 600;
        }
        h1:first-child, h2:first-child, h3:first-child,
        h4:first-child, h5:first-child, h6:first-child { margin-top: 0; }
        h1 { font-size: \(Int(headingSizes[0]))px; }
        h2 { font-size: \(Int(headingSizes[1]))px; }
        h3 { font-size: \(Int(headingSizes[2]))px; }
        h4 { font-size: \(Int(headingSizes[3]))px; }
        h5 { font-size: \(Int(headingSizes[4]))px; }
        h6 { font-size: \(Int(headingSizes[5]))px; }
        p { margin: 0 0 1em; }
        a {
          color: \(cssColor(linkColor));
          text-decoration: underline;
          text-underline-offset: 2px;
        }
        img {
          display: block;
          max-width: 100%;
          height: auto;
          margin: 1.25em 0;
          border-radius: 8px;
        }
        .image-placeholder {
          display: block;
          margin: 1.25em 0;
          padding: 12px 14px;
          color: rgba(0, 0, 0, 0.52);
          background: rgba(0, 0, 0, 0.04);
          border-radius: 8px;
          font-size: 0.95em;
        }
        a.image-placeholder {
          color: \(cssColor(linkColor));
          text-decoration: underline;
          text-underline-offset: 2px;
        }
        blockquote {
          margin: 1.25em 0;
          padding: 0.1em 0 0.1em 1em;
          border-left: 3px solid rgba(0, 0, 0, 0.16);
          color: rgba(0, 0, 0, 0.62);
        }
        blockquote p { margin: 0.35em 0; }
        mark {
          background: #F6E3A1;
          color: inherit;
          padding: 0 0.1em;
          border-radius: 3px;
        }
        ul, ol { margin: 0 0 1em; padding-left: 1.6em; }
        li { margin: 0.25em 0; }
        hr {
          margin: 2em 0;
          border: 0;
          border-top: 1px solid rgba(0, 0, 0, 0.16);
        }
        table {
          width: 100%;
          margin: 1.25em 0;
          border-collapse: collapse;
          font-size: 0.95em;
        }
        th, td {
          padding: 6px 10px;
          border: 1px solid rgba(0, 0, 0, 0.16);
          vertical-align: top;
        }
        th {
          background: rgba(0, 0, 0, 0.04);
          font-weight: 600;
        }
        .align-left { text-align: left; }
        .align-center { text-align: center; }
        .align-right { text-align: right; }
        code {
          font-family: \(monospaceFamily);
          font-size: 0.92em;
        }
        :not(pre) > code {
          padding: 0.12em 0.35em;
          background: rgba(0, 0, 0, 0.06);
          border-radius: 4px;
        }
        .code-block {
          margin: 1.25em 0;
          padding: 10px 12px;
          background: rgba(0, 0, 0, 0.06);
          border-radius: 8px;
        }
        .code-language {
          margin-bottom: 6px;
          color: rgba(0, 0, 0, 0.52);
          font-family: \(monospaceFamily);
          font-size: 11px;
          font-weight: 600;
          letter-spacing: 0.04em;
        }
        pre {
          margin: 0;
          overflow-x: auto;
          white-space: pre-wrap;
          overflow-wrap: anywhere;
        }
        pre code {
          padding: 0;
          background: transparent;
          border-radius: 0;
        }
        @media print {
          body { font-size: \(Int(bodySize))px; }
          main { max-width: none; padding: 0; }
        }
        """
    }

    private static func cssColor(_ color: NSColor) -> String {
        let appearance = NSAppearance(named: .aqua) ?? NSAppearance.currentDrawing()
        var resolved = color
        appearance.performAsCurrentDrawingAppearance {
            resolved = color.usingColorSpace(.sRGB) ?? color
        }

        let red = Int((resolved.redComponent * 255).rounded())
        let green = Int((resolved.greenComponent * 255).rounded())
        let blue = Int((resolved.blueComponent * 255).rounded())
        let alpha = resolved.alphaComponent
        if alpha >= 0.999 {
            return "rgb(\(red), \(green), \(blue))"
        }
        return "rgba(\(red), \(green), \(blue), \(String(format: "%.2f", alpha)))"
    }
}
