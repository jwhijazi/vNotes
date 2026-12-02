import Combine
import Foundation

/// Fetches the metadata for a hovered link.
///
/// Only HTTPS is fetched. The session is ephemeral, cookies are off, the body
/// is capped at 1 MB, and nothing from the page is rendered or executed.
enum LinkPreviewFetcher {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 12
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    static func fetch(_ url: URL) async throws -> LinkPreview {
        guard url.scheme?.lowercased() == "https" else {
            throw LinkPreviewError.unsupported
        }

        var request = URLRequest(url: url,
                                 cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: 8)
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        request.setValue("vNotes/1.0 LinkPreview", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw LinkPreviewError.badResponse
        }
        if let mime = http.mimeType,
           !mime.contains("html"),
           !mime.contains("xml") {
            throw LinkPreviewError.unsupported
        }
        guard !data.isEmpty else { throw LinkPreviewError.noContent }
        guard data.count <= 1_000_000 else { throw LinkPreviewError.tooLarge }

        let html = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        let finalURL = http.url ?? url
        let metadata = LinkPreviewParser.parse(html: html, baseURL: finalURL)

        return LinkPreview(
            url: url,
            title: metadata.title ?? finalURL.host ?? url.host ?? url.absoluteString,
            description: metadata.description,
            siteName: metadata.siteName,
            imageURL: metadata.imageURL
        )
    }
}

/// A small in-memory cache with in-flight de-duplication.
@MainActor
final class LinkPreviewCache {
    static let shared = LinkPreviewCache()

    private var cache: [URL: LinkPreview] = [:]
    private var order: [URL] = []
    private var inFlight: [URL: Task<LinkPreview, Error>] = [:]
    private let limit = 40

    func cached(_ url: URL) -> LinkPreview? { cache[url] }

    func preview(for url: URL) async throws -> LinkPreview {
        if let cached = cache[url] { return cached }
        if let task = inFlight[url] { return try await task.value }

        let task = Task { try await LinkPreviewFetcher.fetch(url) }
        inFlight[url] = task
        defer { inFlight[url] = nil }

        let preview = try await task.value
        cache[url] = preview
        order.removeAll { $0 == url }
        order.append(url)
        while order.count > limit {
            let oldest = order.removeFirst()
            cache[oldest] = nil
        }
        return preview
    }
}

/// The state behind one link preview card.
@MainActor
final class LinkPreviewLoader: ObservableObject {
    enum State {
        case loading
        case loaded(LinkPreview)
        case unsupported
        case failed
    }

    @Published private(set) var state: State
    let url: URL

    init(url: URL) {
        self.url = url
        if url.scheme?.lowercased() != "https" {
            state = .unsupported
        } else if let cached = LinkPreviewCache.shared.cached(url) {
            state = .loaded(cached)
        } else {
            state = .loading
        }
    }

    init(preview: LinkPreview) {
        self.url = preview.url
        state = .loaded(preview)
    }

    func load() async {
        guard url.scheme?.lowercased() == "https",
              case .loading = state else { return }
        do {
            let preview = try await LinkPreviewCache.shared.preview(for: url)
            state = .loaded(preview)
        } catch {
            state = .failed
        }
    }
}
