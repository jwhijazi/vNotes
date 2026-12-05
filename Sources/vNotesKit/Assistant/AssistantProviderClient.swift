import Foundation

/// A provider connection problem, already phrased for the interface. Never
/// show a raw status code or a JSON body.
enum AssistantProviderError: LocalizedError, Equatable, Sendable {
    case invalidURL
    case unauthorized
    case forbidden
    case notFound
    case rateLimited
    case server(Int)
    case network(String)
    case invalidResponse
    case missingModel
    case modelUnavailable
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "That base URL isn't valid. Use one that starts with http:// or https://."
        case .unauthorized:
            return "The provider rejected the API key. Update it in Assistant Settings."
        case .forbidden:
            return "The provider refused the request. Check the key and model in Assistant Settings."
        case .notFound:
            return "The provider didn't return a model list. Enter a model name by hand."
        case .rateLimited:
            return "The provider is rate limiting. Try again in a moment."
        case .server:
            return "The provider had a problem. Try again in a moment."
        case .network(let message):
            return message
        case .invalidResponse:
            return "The provider returned an unexpected response."
        case .missingModel:
            return "Choose a model in Assistant Settings."
        case .modelUnavailable:
            return "That model isn't available. Pick another in Assistant Settings."
        case .emptyResponse:
            return "The provider returned an empty answer. Try again."
        }
    }
}

/// Lists the models a provider offers. Adding this now means the model picker
/// and the connection test share one code path.
struct AssistantProviderClient: Sendable {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    private let transport: Transport

    init(transport: @escaping Transport = AssistantProviderClient.liveTransport) {
        self.transport = transport
    }

    static let liveTransport: Transport = { request in
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AssistantProviderError.invalidResponse
        }
        return (data, http)
    }

    /// Returns the provider's model ids, alphabetically. An empty list means
    /// the connection worked but the provider exposes no model list; the
    /// person can still type a model name.
    func fetchModels(for provider: AssistantProvider, apiKey: String?) async throws -> [String] {
        guard let url = Self.modelsURL(for: provider.normalizedBaseURL) else {
            throw AssistantProviderError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let key = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch provider.wireFormat {
        case .openAICompatible:
            if !key.isEmpty {
                request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            }
        case .anthropic:
            if !key.isEmpty {
                request.setValue(key, forHTTPHeaderField: "x-api-key")
            }
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        }

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport(request)
        } catch let error as AssistantProviderError {
            throw error
        } catch let error as URLError {
            throw AssistantProviderError.network(Self.message(for: error,
                                                             provider: provider))
        } catch {
            throw AssistantProviderError.network(error.localizedDescription)
        }

        try Self.check(status: response.statusCode)

        guard let list = try? JSONDecoder().decode(ModelList.self, from: data) else {
            throw AssistantProviderError.invalidResponse
        }
        let entries = (list.data ?? []) + (list.models ?? [])
        var seen = Set<String>()
        return entries
            .compactMap { $0.id ?? $0.name }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    static func modelsURL(for baseURL: String) -> URL? {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let base = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        let path = base.hasSuffix("/models") ? base : base + "/models"
        guard let url = URL(string: path),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }

    /// Maps an HTTP status to the interface's error words. Shared with the
    /// streaming completion client.
    static func check(status: Int) throws {
        switch status {
        case 200..<300:
            return
        case 401:
            throw AssistantProviderError.unauthorized
        case 403:
            throw AssistantProviderError.forbidden
        case 404:
            throw AssistantProviderError.notFound
        case 429:
            throw AssistantProviderError.rateLimited
        default:
            throw AssistantProviderError.server(status)
        }
    }

    /// Completion requests reach a different endpoint than the model list, so a
    /// 404 here means the chosen model is missing, not that the provider has no
    /// model list.
    static func checkCompletion(status: Int) throws {
        if status == 404 {
            throw AssistantProviderError.modelUnavailable
        }
        try check(status: status)
    }

    static func message(for error: URLError, provider: AssistantProvider) -> String {
        let name = provider.trimmedName.isEmpty ? "the provider" : provider.trimmedName
        switch error.code {
        case .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .networkConnectionLost:
            if provider.kind == .local {
                return "Can't reach \(name) at \(provider.host). Is it running?"
            }
            return "Can't reach \(name). Check your connection and try again."
        case .notConnectedToInternet:
            return "You're offline. Cloud providers need a connection; local providers still work."
        case .timedOut:
            return "The provider took too long to answer."
        default:
            return error.localizedDescription
        }
    }

    private struct ModelList: Decodable {
        struct Entry: Decodable {
            let id: String?
            let name: String?
        }

        let data: [Entry]?
        let models: [Entry]?
    }
}
