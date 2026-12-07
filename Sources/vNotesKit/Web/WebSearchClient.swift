import Foundation

/// One result from a web search. The title falls back to the host when the
/// service returns none.
struct WebSearchResult: Equatable, Sendable, Identifiable {
    var id: String { url.absoluteString }
    let title: String
    let url: URL
    let snippet: String
}

enum WebSearchError: LocalizedError, Equatable, Sendable {
    case missingKey
    case invalidQuery
    case unauthorized
    case rateLimited
    case badResponse(Int)
    case invalidResponse
    case network(String)

    var errorDescription: String? {
        switch self {
        case .missingKey:
            return "Add a search API key in Assistant Settings."
        case .invalidQuery:
            return "Enter a topic to search for."
        case .unauthorized:
            return "The search provider rejected the API key. Update it in Assistant Settings."
        case .rateLimited:
            return "The search provider is rate limiting. Try again in a moment."
        case .badResponse(let code):
            return "The search provider returned an error (\(code))."
        case .invalidResponse:
            return "The search provider returned an unexpected response."
        case .network(let message):
            return message
        }
    }
}

/// Calls one search service and returns clean, de-duplicated results.
struct WebSearchClient: Sendable {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    private let transport: Transport

    init(transport: @escaping Transport = WebSearchClient.liveTransport) {
        self.transport = transport
    }

    static let liveTransport: Transport = { request in
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw WebSearchError.invalidResponse
        }
        return (data, http)
    }

    func search(_ query: String,
                provider: WebSearchProvider,
                apiKey: String,
                limit: Int = 5) async throws -> [WebSearchResult] {
        let cleanQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanQuery.isEmpty else { throw WebSearchError.invalidQuery }
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw WebSearchError.missingKey }

        let request = try Self.request(query: cleanQuery,
                                       provider: provider,
                                       apiKey: key,
                                       limit: limit)

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport(request)
        } catch let error as WebSearchError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError {
            if error.code == .cancelled {
                throw CancellationError()
            }
            throw WebSearchError.network(error.localizedDescription)
        } catch {
            throw WebSearchError.network(error.localizedDescription)
        }

        switch response.statusCode {
        case 200..<300:
            break
        case 401, 403:
            throw WebSearchError.unauthorized
        case 429:
            throw WebSearchError.rateLimited
        default:
            throw WebSearchError.badResponse(response.statusCode)
        }

        return try Self.parse(data, provider: provider, limit: limit)
    }

    // MARK: - Requests

    static func request(query: String,
                        provider: WebSearchProvider,
                        apiKey: String,
                        limit: Int) throws -> URLRequest {
        let count = max(1, min(limit, 10))

        switch provider {
        case .brave:
            var request = try getRequest("https://api.search.brave.com/res/v1/web/search",
                                         query: [("q", query), ("count", String(count))])
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue(apiKey, forHTTPHeaderField: "X-Subscription-Token")
            return request

        case .tavily:
            var request = try postRequest("https://api.tavily.com/search")
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            request.httpBody = try JSONEncoder().encode(
                TavilyRequest(api_key: apiKey,
                              query: query,
                              max_results: count,
                              search_depth: "basic",
                              include_answer: false)
            )
            return request

        case .serpapi:
            return try getRequest("https://serpapi.com/search.json",
                                  query: [("engine", "google"),
                                          ("q", query),
                                          ("num", String(count)),
                                          ("api_key", apiKey)])

        case .bing:
            var request = try getRequest("https://api.bing.microsoft.com/v7.0/search",
                                         query: [("q", query), ("count", String(count))])
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue(apiKey, forHTTPHeaderField: "Ocp-Apim-Subscription-Key")
            return request

        case .exa:
            var request = try postRequest("https://api.exa.ai/search")
            request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            request.httpBody = try JSONEncoder().encode(
                ExaRequest(query: query,
                           numResults: count,
                           type: "auto",
                           contents: ExaRequest.Contents(
                               text: ExaRequest.Contents.Text(maxCharacters: 1_500)
                           ))
            )
            return request
        }
    }

    private static func getRequest(_ urlString: String,
                                   query items: [(String, String)]) throws -> URLRequest {
        guard var components = URLComponents(string: urlString) else {
            throw WebSearchError.invalidResponse
        }
        components.queryItems = items.map { URLQueryItem(name: $0.0, value: $0.1) }
        guard let url = components.url else {
            throw WebSearchError.invalidResponse
        }
        return URLRequest(url: url)
    }

    private static func postRequest(_ urlString: String) throws -> URLRequest {
        guard let url = URL(string: urlString) else {
            throw WebSearchError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    // MARK: - Responses

    static func parse(_ data: Data,
                      provider: WebSearchProvider,
                      limit: Int = 5) throws -> [WebSearchResult] {
        let rows: [(title: String?, url: String?, snippet: String?)]

        switch provider {
        case .brave:
            let response = try decode(BraveResponse.self, from: data)
            rows = (response.web?.results ?? []).map {
                ($0.title, $0.url, $0.description)
            }

        case .tavily:
            let response = try decode(TavilyResponse.self, from: data)
            rows = (response.results ?? []).map {
                ($0.title, $0.url, $0.content)
            }

        case .serpapi:
            let response = try decode(SerpApiResponse.self, from: data)
            rows = (response.organic_results ?? []).map {
                ($0.title, $0.link, $0.snippet)
            }

        case .bing:
            let response = try decode(BingResponse.self, from: data)
            rows = (response.webPages?.value ?? []).map {
                ($0.name, $0.url, $0.snippet)
            }

        case .exa:
            let response = try decode(ExaResponse.self, from: data)
            rows = (response.results ?? []).map {
                ($0.title, $0.url, $0.text ?? $0.summary ?? $0.highlights?.joined(separator: " "))
            }
        }

        var seen = Set<String>()
        var results: [WebSearchResult] = []
        for row in rows {
            guard let rawURL = row.url?.trimmingCharacters(in: .whitespacesAndNewlines),
                  let url = URL(string: rawURL),
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else {
                continue
            }
            guard seen.insert(url.absoluteString).inserted else { continue }

            let title = row.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let snippet = row.snippet?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            results.append(WebSearchResult(
                title: title.isEmpty ? (url.host ?? url.absoluteString) : title,
                url: url,
                snippet: snippet
            ))
            if results.count >= limit { break }
        }
        return results
    }

    private static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw WebSearchError.invalidResponse
        }
    }
}

// MARK: - Wire types

private struct TavilyRequest: Encodable {
    let api_key: String
    let query: String
    let max_results: Int
    let search_depth: String
    let include_answer: Bool
}

private struct ExaRequest: Encodable {
    struct Contents: Encodable {
        struct Text: Encodable {
            let maxCharacters: Int
        }
        let text: Text
    }

    let query: String
    let numResults: Int
    let type: String
    let contents: Contents
}

private struct BraveResponse: Decodable {
    struct Web: Decodable {
        struct Result: Decodable {
            let title: String?
            let url: String?
            let description: String?
        }
        let results: [Result]?
    }
    let web: Web?
}

private struct TavilyResponse: Decodable {
    struct Result: Decodable {
        let title: String?
        let url: String?
        let content: String?
    }
    let results: [Result]?
}

private struct SerpApiResponse: Decodable {
    struct Result: Decodable {
        let title: String?
        let link: String?
        let snippet: String?
    }
    let organic_results: [Result]?
}

private struct BingResponse: Decodable {
    struct WebPages: Decodable {
        struct Value: Decodable {
            let name: String?
            let url: String?
            let snippet: String?
        }
        let value: [Value]?
    }
    let webPages: WebPages?
}

private struct ExaResponse: Decodable {
    struct Result: Decodable {
        let title: String?
        let url: String?
        let text: String?
        let summary: String?
        let highlights: [String]?
    }
    let results: [Result]?
}
