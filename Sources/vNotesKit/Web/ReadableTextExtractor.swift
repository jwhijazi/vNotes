import Foundation

/// A small, dependency-free reader that turns an HTML page into the text a
/// model can use. It never renders or executes anything: it removes scripts
/// and styles, prefers the article body, strips the remaining tags, decodes
/// entities, and normalizes whitespace.
enum ReadableTextExtractor {
    static func title(from html: String) -> String? {
        if let title = firstMatch("<title[^>]*>(.*?)</title>", in: html, dotMatches: true) {
            let clean = decodeEntities(title).trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty { return clean }
        }
        if let og = metaContent("og:title", in: html) {
            let clean = decodeEntities(og).trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty { return clean }
        }
        if let heading = firstMatch("<h1[^>]*>(.*?)</h1>", in: html, dotMatches: true) {
            let clean = plainText(heading)
            if !clean.isEmpty { return clean }
        }
        return nil
    }

    static func text(from html: String, limitWords: Int) -> (text: String, isTruncated: Bool) {
        var content = html
        content = removing("<!--.*?-->", from: content, dotMatches: true)
        content = removing("<(script|style|noscript|svg|iframe|template)\\b[^>]*>.*?</\\1>",
                           from: content,
                           dotMatches: true)
        content = contentRegion(content)
        content = replacing("<br\\s*/?>", with: "\n", in: content)
        content = replacing("</(p|div|section|article|main|header|footer|li|tr|h[1-6]|blockquote|pre)>",
                            with: "\n",
                            in: content)
        content = replacing("<li\\b[^>]*>", with: "\n• ", in: content)
        content = replacing("<h[1-6]\\b[^>]*>", with: "\n\n", in: content)
        content = replacing("<t[dh]\\b[^>]*>", with: " ", in: content)
        // Block tags already became newlines. The rest are inline, so removing
        // them keeps "world</b>." from turning into "world .".
        content = replacing("<[^>]+>", with: "", in: content)
        content = decodeEntities(content)

        var lines: [String] = []
        for line in content.components(separatedBy: "\n") {
            let clean = line
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            guard !clean.isEmpty, lines.last != clean else { continue }
            lines.append(clean)
        }

        return WebText.truncate(lines.joined(separator: "\n"), toWords: limitWords)
    }

    // MARK: - Content

    /// Prefers the semantic article body, then main, then body, then the page.
    private static func contentRegion(_ html: String) -> String {
        for tag in ["article", "main"] {
            if let match = firstMatch("<\(tag)\\b[^>]*>(.*?)</\(tag)>",
                                      in: html,
                                      dotMatches: true) {
                return match
            }
        }
        if let body = firstMatch("<body\\b[^>]*>(.*?)</body>", in: html, dotMatches: true) {
            return body
        }
        return html
    }

    private static func plainText(_ fragment: String) -> String {
        decodeEntities(replacing("<[^>]+>", with: " ", in: fragment))
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Entities

    private static let entities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
        "nbsp": " ", "mdash": "—", "ndash": "–", "hellip": "…",
        "rsquo": "’", "lsquo": "‘", "ldquo": "“", "rdquo": "”",
        "copy": "©", "reg": "®", "trade": "™", "middot": "·", "bull": "•"
    ]

    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }

        var result = ""
        var index = text.startIndex
        while index < text.endIndex {
            guard text[index] == "&",
                  let semicolon = text[index...].firstIndex(of: ";"),
                  text.distance(from: index, to: semicolon) <= 10 else {
                result.append(text[index])
                index = text.index(after: index)
                continue
            }

            let body = String(text[text.index(after: index)..<semicolon])
            if let decoded = decodeEntityBody(body) {
                result += decoded
                index = text.index(after: semicolon)
            } else {
                result.append(text[index])
                index = text.index(after: index)
            }
        }
        return result
    }

    private static func decodeEntityBody(_ body: String) -> String? {
        if body.hasPrefix("#x") || body.hasPrefix("#X") {
            guard let value = UInt32(body.dropFirst(2), radix: 16),
                  let scalar = Unicode.Scalar(value) else { return nil }
            return String(scalar)
        }
        if body.hasPrefix("#") {
            guard let value = UInt32(body.dropFirst()),
                  let scalar = Unicode.Scalar(value) else { return nil }
            return String(scalar)
        }
        return entities[body.lowercased()]
    }

    // MARK: - HTML helpers

    private static func metaContent(_ key: String, in html: String) -> String? {
        for tag in matches("<meta\\s+[^>]*>", in: html) {
            let attributes = attributes(in: tag)
            guard (attributes["property"] ?? attributes["name"])?.lowercased() == key else {
                continue
            }
            return attributes["content"]
        }
        return nil
    }

    private static func attributes(in tag: String) -> [String: String] {
        guard let regex = try? NSRegularExpression(
            pattern: "([A-Za-z_:][-A-Za-z0-9_:.]*)\\s*=\\s*[\"']([^\"']*)[\"']",
            options: [.caseInsensitive]
        ) else { return [:] }

        var result: [String: String] = [:]
        let ns = tag as NSString
        regex.enumerateMatches(in: tag,
                               range: NSRange(location: 0, length: ns.length)) { match, _, _ in
            guard let match, match.numberOfRanges == 3 else { return }
            let key = ns.substring(with: match.range(at: 1)).lowercased()
            let value = ns.substring(with: match.range(at: 2))
            result[key] = value
        }
        return result
    }

    private static func matches(_ pattern: String,
                                in text: String,
                                dotMatches: Bool = false) -> [String] {
        guard let regex = regex(pattern, dotMatches: dotMatches) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            .map { ns.substring(with: $0.range) }
    }

    private static func firstMatch(_ pattern: String,
                                   in text: String,
                                   dotMatches: Bool = false) -> String? {
        guard let regex = regex(pattern, dotMatches: dotMatches) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text,
                                           range: NSRange(location: 0, length: ns.length)) else {
            return nil
        }
        let range = match.numberOfRanges > 1 ? match.range(at: 1) : match.range
        guard range.location != NSNotFound else { return nil }
        return ns.substring(with: range)
    }

    private static func removing(_ pattern: String,
                                 from text: String,
                                 dotMatches: Bool = false) -> String {
        replacing(pattern, with: "", in: text, dotMatches: dotMatches)
    }

    private static func replacing(_ pattern: String,
                                  with replacement: String,
                                  in text: String,
                                  dotMatches: Bool = false) -> String {
        guard let regex = regex(pattern, dotMatches: dotMatches) else { return text }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.stringByReplacingMatches(in: text,
                                             range: range,
                                             withTemplate: replacement)
    }

    private static func regex(_ pattern: String, dotMatches: Bool) -> NSRegularExpression? {
        var options: NSRegularExpression.Options = [.caseInsensitive]
        if dotMatches {
            options.insert(.dotMatchesLineSeparators)
        }
        return try? NSRegularExpression(pattern: pattern, options: options)
    }
}
