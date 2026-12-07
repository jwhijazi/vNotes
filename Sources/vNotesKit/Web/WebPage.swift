import Foundation

/// One web page fetched for the Assistant: its readable text, not its HTML.
struct WebPage: Equatable, Sendable {
    let requestedURL: URL
    let finalURL: URL
    let title: String
    let text: String
    let wordCount: Int
    let isTruncated: Bool

    var host: String {
        finalURL.host ?? requestedURL.host ?? requestedURL.absoluteString
    }
}

/// Fetch problems, already phrased for the interface.
enum WebFetchError: LocalizedError, Equatable, Sendable {
    case invalidURL
    case insecureURL
    case blockedHost
    case tooManyRedirects
    case badResponse(Int)
    case invalidResponse
    case unsupportedContent
    case pageTooLarge
    case emptyPage
    case network(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "That web address isn't valid."
        case .insecureURL:
            return "Only HTTPS pages can be fetched."
        case .blockedHost:
            return "That address points to this Mac or a local network."
        case .tooManyRedirects:
            return "The page redirected too many times."
        case .badResponse(let code):
            return "The page returned an error (\(code))."
        case .invalidResponse:
            return "The page returned an unexpected response."
        case .unsupportedContent:
            return "That link isn't a readable web page."
        case .pageTooLarge:
            return "That page is too large to fetch."
        case .emptyPage:
            return "That page had no readable text."
        case .network(let message):
            return message
        }
    }
}

/// URL parsing and the address guard shared by the fetcher and the input row.
enum WebURL {
    /// Turns what a person types into an HTTPS URL. A missing scheme becomes
    /// https://; anything that is not HTTPS returns nil.
    static func parseUserInput(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let candidate = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard let url = URL(string: candidate),
              url.scheme?.lowercased() == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }

    /// A fetch target must be HTTPS and must not address this Mac or a local
    /// network. The fetcher re-checks every redirect hop with this.
    static func validateForFetch(_ url: URL) throws {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            throw WebFetchError.invalidURL
        }
        guard scheme == "https" else {
            throw WebFetchError.insecureURL
        }
        guard let host = url.host, !host.isEmpty else {
            throw WebFetchError.invalidURL
        }
        guard !isBlockedHost(host) else {
            throw WebFetchError.blockedHost
        }
    }

    /// True for loopback, link-local, private, and other non-public addresses,
    /// plus local-only names. Only literal addresses are checked; DNS names
    /// that resolve to a private address are a known residual risk.
    static func isBlockedHost(_ host: String) -> Bool {
        var name = host.lowercased()
        if name.hasPrefix("["), name.hasSuffix("]") {
            name = String(name.dropFirst().dropLast())
        }
        if name == "localhost" || name.hasSuffix(".localhost") || name.hasSuffix(".local") {
            return true
        }
        if let octets = ipv4Octets(name) {
            return isPrivateIPv4(octets)
        }
        if name.contains(":") {
            return isPrivateIPv6(name)
        }
        return false
    }

    private static func ipv4Octets(_ host: String) -> [Int]? {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var octets: [Int] = []
        for part in parts {
            guard !part.isEmpty,
                  part.allSatisfy(\.isNumber),
                  let value = Int(part),
                  (0...255).contains(value) else {
                return nil
            }
            octets.append(value)
        }
        return octets
    }

    private static func isPrivateIPv4(_ octets: [Int]) -> Bool {
        guard octets.count == 4 else { return true }
        let a = octets[0]
        let b = octets[1]
        switch a {
        case 0, 10, 127:
            return true
        case 100:
            return (64...127).contains(b)      // carrier-grade NAT
        case 169:
            return b == 254                   // link-local
        case 172:
            return (16...31).contains(b)       // private
        case 192:
            return b == 168 || b == 0          // private, documentation
        case 198:
            return b == 18 || b == 19          // benchmarking
        default:
            return a >= 224                   // multicast and reserved
        }
    }

    private static func isPrivateIPv6(_ host: String) -> Bool {
        if host == "::" || host == "::1" {
            return true
        }
        if host.hasPrefix("fe80:") || host.hasPrefix("fc") || host.hasPrefix("fd") {
            return true
        }
        if host.hasPrefix("ff") {
            return true
        }
        if host.hasPrefix("::ffff:") {
            let tail = String(host.dropFirst("::ffff:".count))
            if let octets = ipv4Octets(tail) {
                return isPrivateIPv4(octets)
            }
        }
        return false
    }
}

/// Word counting and budget-aware truncation used by the fetcher and the
/// context builder.
enum WebText {
    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace }).count
    }

    /// Keeps whole lines where possible and cuts the last line at a word
    /// boundary, so Markdown structure survives.
    static func truncate(_ text: String, toWords limit: Int) -> (text: String, isTruncated: Bool) {
        guard limit > 0 else {
            return ("", !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        guard wordCount(text) > limit else { return (text, false) }

        var kept: [String] = []
        var count = 0
        for line in text.components(separatedBy: "\n") {
            let words = line.split(whereSeparator: { $0.isWhitespace })
            if count + words.count <= limit {
                kept.append(line)
                count += words.count
                continue
            }
            let remaining = limit - count
            if remaining > 0 {
                kept.append(words.prefix(remaining).joined(separator: " "))
            }
            break
        }
        return (kept.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines), true)
    }
}
