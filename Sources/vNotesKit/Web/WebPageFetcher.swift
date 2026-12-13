import Foundation

/// Fetches one web page as readable text.
///
/// HTTPS only. The session is ephemeral, cookies are off, redirects are
/// followed by hand so every hop is checked against `WebURL`, and the body is
/// capped. Nothing is rendered or executed.
struct WebPageFetcher: Sendable {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    static let maxBytes = 2_000_000
    static let maxRedirects = 5

    private let transport: Transport

    init(transport: @escaping Transport = WebPageFetcher.liveTransport) {
        self.transport = transport
    }

    static let liveTransport: Transport = { request in
        try await liveSession.data(for: request)
    }

    private static let liveSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration,
                          delegate: NoRedirectDelegate(),
                          delegateQueue: nil)
    }()

    /// Fetches a page and keeps its HTML, for turning it into a note.
    func fetchDocument(_ url: URL) async throws -> WebDocument {
        let payload = try await fetchPayload(url)
        return WebDocument(requestedURL: payload.requestedURL,
                           finalURL: payload.finalURL,
                           title: payload.title,
                           html: payload.body,
                           isHTML: payload.isHTML)
    }

    func fetch(_ url: URL, limitWords: Int = 4_000) async throws -> WebPage {
        let payload = try await fetchPayload(url)
        let raw = payload.body
        let isHTML = payload.isHTML
        let title = payload.title
        let finalURL = payload.finalURL

        let extracted: (text: String, isTruncated: Bool)
        if isHTML {
            extracted = ReadableTextExtractor.text(from: raw, limitWords: limitWords)
        } else {
            extracted = WebText.truncate(raw, toWords: limitWords)
        }

        let text = extracted.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw WebFetchError.emptyPage
        }

        return WebPage(requestedURL: url,
                       finalURL: finalURL,
                       title: title,
                       text: text,
                       wordCount: WebText.wordCount(text),
                       isTruncated: extracted.isTruncated)
    }

    private struct Payload: Sendable {
        let requestedURL: URL
        let finalURL: URL
        let title: String
        let body: String
        let isHTML: Bool
    }

    /// The one fetch loop. Redirects are followed by hand so every hop is
    /// checked, and the body is capped before it is decoded.
    private func fetchPayload(_ url: URL) async throws -> Payload {
        var current = url

        for _ in 0...Self.maxRedirects {
            try Task.checkCancellation()
            try WebURL.validateForFetch(current)

            var request = URLRequest(url: current,
                                     cachePolicy: .reloadIgnoringLocalCacheData,
                                     timeoutInterval: 15)
            request.setValue("text/html,application/xhtml+xml,text/plain;q=0.9,*/*;q=0.1",
                             forHTTPHeaderField: "Accept")
            request.setValue("vNotes/1.0 WebFetch", forHTTPHeaderField: "User-Agent")

            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await transport(request)
            } catch let error as WebFetchError {
                throw error
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as URLError {
                if error.code == .cancelled {
                    throw CancellationError()
                }
                throw WebFetchError.network(Self.message(for: error))
            } catch {
                throw WebFetchError.network(error.localizedDescription)
            }

            guard let http = response as? HTTPURLResponse else {
                throw WebFetchError.invalidResponse
            }

            if (300..<400).contains(http.statusCode),
               let location = http.value(forHTTPHeaderField: "Location"),
               let next = URL(string: location, relativeTo: current)?.absoluteURL {
                current = next
                continue
            }

            guard (200..<300).contains(http.statusCode) else {
                throw WebFetchError.badResponse(http.statusCode)
            }
            guard data.count <= Self.maxBytes else {
                throw WebFetchError.pageTooLarge
            }
            guard !data.isEmpty else {
                throw WebFetchError.emptyPage
            }

            let mime = (http.mimeType ?? "").lowercased()
            let isHTML = mime.contains("html") || mime.contains("xml")
            let isText = mime.hasPrefix("text/") || mime.contains("markdown")
            guard mime.isEmpty || isHTML || isText else {
                throw WebFetchError.unsupportedContent
            }

            let raw = String(data: data, encoding: .utf8)
                ?? String(decoding: data, as: UTF8.self)
            let finalURL = http.url ?? current
            let title = (isHTML ? ReadableTextExtractor.title(from: raw) : nil)
                ?? finalURL.host
                ?? finalURL.absoluteString

            return Payload(requestedURL: url,
                           finalURL: finalURL,
                           title: title,
                           body: raw,
                           isHTML: isHTML)
        }

        throw WebFetchError.tooManyRedirects
    }

    private static func message(for error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet:
            return "You're offline."
        case .timedOut:
            return "The page took too long to load."
        case .cannotFindHost, .dnsLookupFailed:
            return "That site couldn't be found."
        case .cannotConnectToHost:
            return "Couldn't connect to that site."
        case .secureConnectionFailed, .serverCertificateUntrusted:
            return "That site's certificate isn't trusted."
        default:
            return error.localizedDescription
        }
    }
}

/// URLSession follows redirects by default. The fetcher follows them itself so
/// it can check each hop, so the session is told to hand the 3xx response back.
/// The delegate holds no state.
private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    nonisolated func urlSession(_ session: URLSession,
                                task: URLSessionTask,
                                willPerformHTTPRedirection response: HTTPURLResponse,
                                newRequest request: URLRequest,
                                completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
