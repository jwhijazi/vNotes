import Foundation

/// The useful part of a web page for a link preview.
struct LinkPreview: Sendable {
    let url: URL
    let title: String
    let description: String?
    let siteName: String?
    let imageURL: URL?
}

enum LinkPreviewError: Error {
    case unsupported
    case badResponse
    case noContent
    case tooLarge
}

/// A small, dependency-free reader for the metadata a link preview needs.
///
/// It never renders or executes HTML. It reads `<title>` and the common meta
/// tags, then decodes the entities that appear in titles and descriptions.
enum LinkPreviewParser {
    struct Metadata {
        let title: String?
        let description: String?
        let siteName: String?
        let imageURL: URL?
    }

    static func parse(html: String, baseURL: URL) -> Metadata {
        let meta = metaTags(in: html)
        let title = meta["og:title"]
            ?? meta["twitter:title"]
            ?? firstMatch("<title[^>]*>(.*?)</title>", in: html, dotMatches: true)
        let description = meta["og:description"]
            ?? meta["description"]
            ?? meta["twitter:description"]
        let siteName = meta["og:site_name"] ?? baseURL.host
        let image = meta["og:image"].flatMap { resolveImage($0, baseURL: baseURL) }

        return Metadata(
            title: clean(title, limit: 160),
            description: clean(description, limit: 320),
            siteName: clean(siteName, limit: 60),
            imageURL: image
        )
    }

    private static func metaTags(in html: String) -> [String: String] {
        var result: [String: String] = [:]
        for tag in matches("<meta\\s+[^>]*>", in: html) {
            let attributes = attributes(in: tag)
            guard let key = (attributes["property"] ?? attributes["name"])?.lowercased(),
                  let content = attributes["content"] else { continue }
            result[key] = content
        }
        return result
    }

    private static func attributes(in tag: String) -> [String: String] {
        var result: [String: String] = [:]
        guard let regex = try? NSRegularExpression(
            pattern: "([A-Za-z_:][-A-Za-z0-9_:.]*)\\s*=\\s*[\"']([^\"']*)[\"']",
            options: [.caseInsensitive]
        ) else { return result }

        let ns = tag as NSString
        regex.enumerateMatches(in: tag,
                               options: [],
                               range: NSRange(location: 0, length: ns.length)) { match, _, _ in
            guard let match, match.numberOfRanges == 3 else { return }
            let key = ns.substring(with: match.range(at: 1)).lowercased()
            let value = ns.substring(with: match.range(at: 2))
            result[key] = value
        }
        return result
    }

    private static func matches(_ pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: [.caseInsensitive, .dotMatchesLineSeparators]
        ) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text,
                             options: [],
                             range: NSRange(location: 0, length: ns.length))
            .map { ns.substring(with: $0.range) }
    }

    private static func firstMatch(_ pattern: String,
                                   in text: String,
                                   dotMatches: Bool = false) -> String? {
        var options: NSRegularExpression.Options = [.caseInsensitive]
        if dotMatches { options.insert(.dotMatchesLineSeparators) }
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text,
                                           options: [],
                                           range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else { return nil }
        return ns.substring(with: match.range(at: 1))
    }

    private static func clean(_ value: String?, limit: Int) -> String? {
        guard var value else { return nil }
        value = decodeEntities(value)
        value = value.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if value.count > limit {
            value = String(value.prefix(limit)).trimmingCharacters(in: .whitespaces) + "…"
        }
        return value
    }

    private static func decodeEntities(_ text: String) -> String {
        var text = text
        let named = [
            "&amp;": "&",
            "&lt;": "<",
            "&gt;": ">",
            "&quot;": "\"",
            "&#39;": "'",
            "&apos;": "'",
            "&nbsp;": " "
        ]
        for (entity, replacement) in named {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }

        guard let regex = try? NSRegularExpression(pattern: "&#(x?)([0-9A-Fa-f]+);") else {
            return text
        }
        let ns = text as NSString
        var replacements: [(NSRange, String)] = []
        regex.enumerateMatches(in: text,
                               options: [],
                               range: NSRange(location: 0, length: ns.length)) { match, _, _ in
            guard let match, match.numberOfRanges == 3 else { return }
            let isHex = ns.substring(with: match.range(at: 1)).lowercased() == "x"
            let digits = ns.substring(with: match.range(at: 2))
            guard let value = UInt32(digits, radix: isHex ? 16 : 10),
                  let scalar = UnicodeScalar(value) else { return }
            replacements.append((match.range, String(scalar)))
        }
        for (range, replacement) in replacements.reversed() {
            text = (text as NSString).replacingCharacters(in: range, with: replacement)
        }
        return text
    }

    private static func resolveImage(_ value: String, baseURL: URL) -> URL? {
        guard let url = URL(string: value, relativeTo: baseURL)?.absoluteURL,
              url.scheme?.lowercased() == "https" else { return nil }
        return url
    }
}
