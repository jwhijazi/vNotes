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
    static func placeholderText(for raw: String) -> String {
        guard let parts = parts(in: raw) else { return raw }
        let label = isRemote(raw) ? "Remote image" : "Image not found"
        return parts.alt.isEmpty ? label : "\(label): \(parts.alt)"
    }
}
