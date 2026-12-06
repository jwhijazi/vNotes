import Foundation
import ImageIO
import UniformTypeIdentifiers

/// `![alt](path)` parsing and local file lookup, shared by the Markdown
/// preview and the HTML export so the two stay in step.
enum MarkdownImage {
    struct Parts: Equatable {
        let alt: String
        let path: String
    }

    static func parts(in raw: String) -> Parts? {
        guard raw.hasPrefix("!["),
              let close = raw.range(of: "]("),
              raw.hasSuffix(")") else { return nil }
        let altStart = raw.index(raw.startIndex, offsetBy: 2)
        let alt = String(raw[altStart..<close.lowerBound])
        let path = String(raw[close.upperBound..<raw.index(before: raw.endIndex)])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !path.isEmpty else { return nil }
        return Parts(alt: alt, path: path)
    }

    /// Local files only. A remote URL returns nil, so neither the preview nor
    /// an export ever fetches a picture over the network.
    static func fileURL(path: String, baseURL: URL?) -> URL? {
        let decoded = path.removingPercentEncoding ?? path
        if let url = URL(string: path), let scheme = url.scheme?.lowercased() {
            return scheme == "file" ? url : nil
        }
        if decoded.hasPrefix("/") {
            return URL(fileURLWithPath: decoded)
        }
        guard let baseURL else { return nil }
        return baseURL.appendingPathComponent(decoded)
    }

    /// A standalone `data:` URI, so an exported HTML file travels alone.
    /// Unreadable or undecodable bytes return nil, so the export falls back to
    /// the placeholder instead of shipping a broken image.
    static func dataURL(for fileURL: URL) -> String? {
        guard let data = try? Data(contentsOf: fileURL),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              CGImageSourceCreateImageAtIndex(source, 0, nil) != nil else {
            return nil
        }
        let mime = mimeType(for: fileURL.pathExtension)
        return "data:\(mime);base64,\(data.base64EncodedString())"
    }

    static func mimeType(for pathExtension: String) -> String {
        guard let type = UTType(filenameExtension: pathExtension),
              type.conforms(to: .image),
              let mime = type.preferredMIMEType else {
            return "image/png"
        }
        return mime
    }

    /// True when the link points at the network. Those are never fetched.
    static func isRemote(_ raw: String) -> Bool {
        guard let parts = parts(in: raw),
              let scheme = URL(string: parts.path)?.scheme?.lowercased() else {
            return false
        }
        return scheme != "file"
    }

    /// Plain text for a picture that cannot be drawn. The alt text is kept so
    /// the note still reads and VoiceOver still says what the picture was.
    static func placeholderText(for raw: String, fileExists: Bool = false) -> String {
        guard let parts = parts(in: raw) else { return raw }
        let label: String
        if isRemote(raw) {
            label = "Remote image"
        } else if fileExists {
            label = "Image can't be opened"
        } else {
            label = "Image not found"
        }
        return parts.alt.isEmpty ? label : "\(label): \(parts.alt)"
    }

    /// True when the local file the link names is on disk. Remote links always
    /// return false.
    static func localFileExists(_ raw: String, baseURL: URL?) -> Bool {
        guard let parts = parts(in: raw),
              !isRemote(raw),
              let fileURL = fileURL(path: parts.path, baseURL: baseURL) else {
            return false
        }
        return FileManager.default.fileExists(atPath: fileURL.path)
    }

    // MARK: - Relinking a missing picture

    static let locateScheme = "vnotes-image-locate"

    static func locateLink(path: String, alt: String) -> URL? {
        var components = URLComponents()
        components.scheme = locateScheme
        components.host = "locate"
        components.queryItems = [
            URLQueryItem(name: "path", value: path),
            URLQueryItem(name: "alt", value: alt)
        ]
        return components.url
    }

    static func locateRequest(from link: URL) -> (path: String, alt: String)? {
        guard link.scheme == locateScheme,
              let components = URLComponents(url: link, resolvingAgainstBaseURL: false),
              let path = components.queryItems?.first(where: { $0.name == "path" })?.value,
              !path.isEmpty else { return nil }
        let alt = components.queryItems?.first(where: { $0.name == "alt" })?.value ?? ""
        return (path, alt)
    }

    // MARK: - Saving a remote picture

    static let saveScheme = "vnotes-image-save"

    /// The click target drawn for a remote picture. Saving is always an
    /// explicit click; nothing is fetched just by opening the preview.
    static func saveLink(for remoteURL: URL, alt: String) -> URL? {
        var components = URLComponents()
        components.scheme = saveScheme
        components.host = "save"
        components.queryItems = [
            URLQueryItem(name: "url", value: remoteURL.absoluteString),
            URLQueryItem(name: "alt", value: alt)
        ]
        return components.url
    }

    static func saveRequest(from link: URL) -> (url: URL, alt: String)? {
        guard link.scheme == saveScheme,
              let components = URLComponents(url: link, resolvingAgainstBaseURL: false),
              let remote = components.queryItems?.first(where: { $0.name == "url" })?.value,
              let url = URL(string: remote),
              url.scheme?.lowercased() == "https" else { return nil }
        let alt = components.queryItems?.first(where: { $0.name == "alt" })?.value ?? ""
        return (url, alt)
    }

    /// Points every image link for `url` at the newly stored file, leaving
    /// ordinary links and other images alone.
    static func replacingRemoteImageLinks(in text: String,
                                          url: URL,
                                          with relativePath: String) -> String {
        replacingImageLinks(in: text,
                            path: url.absoluteString,
                            with: relativePath)
    }

    /// General form used by relinking: every image whose link text is exactly
    /// `path` moves to `relativePath`. Ordinary links stay unchanged.
    static func replacingImageLinks(in text: String,
                                    path: String,
                                    with relativePath: String) -> String {
        guard !path.isEmpty else { return text }
        let target = NSRegularExpression.escapedPattern(for: path)
        let pattern = "!\\[([^\\]]*)\\]\\(\\s*\(target)\\s*\\)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.stringByReplacingMatches(in: text,
                                              range: range,
                                              withTemplate: "![$1](\(relativePath))")
    }
}

extension NSAttributedString.Key {
    /// The local file behind a drawn picture, for preview menu actions.
    static let vNotesImagePath = NSAttributedString.Key("vNotes.imagePath")
}
