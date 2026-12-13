import Foundation
import UniformTypeIdentifiers

/// A picture downloaded for an imported note, ready to be stored beside it.
struct WebNoteImage: Equatable, Sendable {
    let remoteURL: URL
    let data: Data
    let fileExtension: String
    let preferredName: String
}

/// One page ready to become a note.
struct WebPageImport: Equatable, Sendable {
    let title: String
    let markdown: String
    let finalURL: URL
    let imageURLs: [URL]
    let isTruncated: Bool
}

/// Fetches a page and turns it into a Markdown note.
///
/// Conversion is deterministic. The optional Assistant pass happens in the
/// sheet, before pictures are downloaded, so a shortened note only keeps the
/// pictures it still points at.
struct WebNoteImporter: Sendable {
    typealias ImageTransport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    static let maxWords = 4_000
    static let maxImages = 20
    static let maxImageBytes = 15_000_000

    private let fetcher: WebPageFetcher
    private let imageTransport: ImageTransport

    init(fetcher: WebPageFetcher = WebPageFetcher(),
         imageTransport: @escaping ImageTransport = WebNoteImporter.liveImageTransport) {
        self.fetcher = fetcher
        self.imageTransport = imageTransport
    }

    static let liveImageTransport: ImageTransport = { request in
        try await liveImageSession.data(for: request)
    }

    private static let liveImageSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    /// Reads the page and converts its article to Markdown. Pictures stay as
    /// remote links until `downloadImages` runs.
    func fetchPage(from url: URL) async throws -> WebPageImport {
        let document = try await fetcher.fetchDocument(url)
        let conversion = HTMLMarkdownConverter.convert(html: document.html, baseURL: document.finalURL)

        let title = Self.title(document.title, fallback: document.finalURL)
        var markdown = Self.removingLeadingTitle(conversion.markdown, title: title)
        guard Self.hasProse(markdown) else {
            throw WebFetchError.emptyPage
        }

        let truncated = WebText.truncate(markdown, toWords: Self.maxWords)
        markdown = truncated.text
        if truncated.isTruncated {
            markdown += "\n\n…"
        }

        return WebPageImport(title: title,
                             markdown: markdown,
                             finalURL: document.finalURL,
                             imageURLs: conversion.imageURLs,
                             isTruncated: truncated.isTruncated)
    }

    /// Downloads the page pictures that `markdown` still points at. A picture
    /// that fails stays a remote link, which the preview can save later.
    func downloadImages(referencedIn markdown: String,
                        from page: WebPageImport,
                        onProgress: (@MainActor @Sendable (Int, Int) -> Void)? = nil) async -> [WebNoteImage] {
        var seen = Set<String>()
        let candidates = page.imageURLs.filter { url in
            guard markdown.contains(url.absoluteString) else { return false }
            return seen.insert(url.absoluteString).inserted
        }
        let limited = Array(candidates.prefix(Self.maxImages))
        guard !limited.isEmpty else { return [] }

        var images: [WebNoteImage] = []
        for (index, url) in limited.enumerated() {
            if Task.isCancelled { break }
            await onProgress?(index + 1, limited.count)
            guard let image = await downloadImage(url) else { continue }
            images.append(image)
        }
        return images
    }

    private func downloadImage(_ url: URL) async -> WebNoteImage? {
        do {
            try WebURL.validateForFetch(url)
            var request = URLRequest(url: url,
                                     cachePolicy: .reloadIgnoringLocalCacheData,
                                     timeoutInterval: 15)
            request.setValue("image/*", forHTTPHeaderField: "Accept")
            request.setValue("vNotes/1.0 ImageFetch", forHTTPHeaderField: "User-Agent")

            let (data, response) = try await imageTransport(request)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  data.count <= Self.maxImageBytes,
                  let fileExtension = Self.imageExtension(mime: http.mimeType, url: url) else {
                return nil
            }

            let name = url.deletingPathExtension().lastPathComponent
            return WebNoteImage(remoteURL: url,
                                data: data,
                                fileExtension: fileExtension,
                                preferredName: name.isEmpty ? "Image" : name)
        } catch {
            return nil
        }
    }

    // MARK: - Helpers

    static func title(_ raw: String, fallback url: URL) -> String {
        let decoded = ReadableTextExtractor.decodeEntities(raw)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !decoded.isEmpty { return decoded }
        return url.host ?? url.absoluteString
    }

    /// The note title becomes the heading, so a matching first heading is
    /// removed instead of appearing twice.
    static func removingLeadingTitle(_ markdown: String, title: String) -> String {
        let lines = markdown.components(separatedBy: "\n")
        guard let firstIndex = lines.firstIndex(where: {
            !$0.trimmingCharacters(in: .whitespaces).isEmpty
        }) else { return markdown }

        let first = lines[firstIndex].trimmingCharacters(in: .whitespaces)
        guard first.hasPrefix("#") else { return markdown }

        let heading = first
            .drop { $0 == "#" }
            .trimmingCharacters(in: .whitespaces)
        guard normalized(heading) == normalized(title) else { return markdown }

        var rest = Array(lines[(firstIndex + 1)...])
        while let firstRest = rest.first, firstRest.trimmingCharacters(in: .whitespaces).isEmpty {
            rest.removeFirst()
        }
        return rest.joined(separator: "\n")
    }

    private static func normalized(_ text: String) -> String {
        text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private static func hasProse(_ markdown: String) -> Bool {
        markdown.contains { $0.isLetter || $0.isNumber }
    }

    static func imageExtension(mime: String?, url: URL) -> String? {
        if let mime,
           let type = UTType(mimeType: mime),
           type.conforms(to: .image),
           let preferred = type.preferredFilenameExtension {
            return preferred
        }
        let allowed: Set<String> = ["png", "jpg", "jpeg", "gif", "heic", "heif",
                                    "webp", "tiff", "bmp"]
        let ext = url.pathExtension.lowercased()
        return allowed.contains(ext) ? ext : nil
    }
}
