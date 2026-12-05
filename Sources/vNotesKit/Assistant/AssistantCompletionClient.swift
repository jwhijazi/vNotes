import Foundation

/// One turn in a conversation. The Assistant panel sends the prior turns so
/// follow-up questions keep their context.
struct AssistantChatTurn: Equatable, Sendable {
    enum Role: String, Sendable {
        case user
        case assistant
    }

    let role: Role
    let content: String
}

/// Streams a chat completion from a provider. The model-list client stays
/// separate so its transport is simple; this one is all about SSE.
struct AssistantCompletionClient: Sendable {
    typealias StreamTransport = @Sendable (URLRequest) async throws -> AsyncThrowingStream<String, Error>

    private let streamTransport: StreamTransport

    init(streamTransport: @escaping StreamTransport = AssistantCompletionClient.liveTransport) {
        self.streamTransport = streamTransport
    }

    static let liveTransport: StreamTransport = { request in
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AssistantProviderError.invalidResponse
        }
        try AssistantProviderClient.checkCompletion(status: http.statusCode)

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await line in bytes.lines {
                        continuation.yield(line)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Yields the text deltas as they arrive. The caller appends them to a
    /// draft; cancellation finishes the stream with `CancellationError`.
    func stream(for provider: AssistantProvider,
                apiKey: String?,
                system: String,
                user: String) -> AsyncThrowingStream<String, Error> {
        stream(for: provider,
               apiKey: apiKey,
               system: system,
               messages: [AssistantChatTurn(role: .user, content: user)])
    }

    /// The multi-turn form used by the Assistant panel.
    func stream(for provider: AssistantProvider,
                apiKey: String?,
                system: String,
                messages: [AssistantChatTurn]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let request = try Self.request(for: provider,
                                                   apiKey: apiKey,
                                                   system: system,
                                                   messages: messages)
                    let lines = try await streamTransport(request)
                    for try await line in lines {
                        try Task.checkCancellation()
                        if let text = try Self.delta(from: line, provider: provider) {
                            continuation.yield(text)
                        }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: CancellationError())
                } catch let error as URLError {
                    continuation.finish(throwing: AssistantProviderError.network(
                        AssistantProviderClient.message(for: error, provider: provider)
                    ))
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func request(for provider: AssistantProvider,
                        apiKey: String?,
                        system: String,
                        user: String) throws -> URLRequest {
        try request(for: provider,
                    apiKey: apiKey,
                    system: system,
                    messages: [AssistantChatTurn(role: .user, content: user)])
    }

    static func request(for provider: AssistantProvider,
                        apiKey: String?,
                        system: String,
                        messages: [AssistantChatTurn]) throws -> URLRequest {
        guard !provider.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AssistantProviderError.missingModel
        }
        guard let url = completionURL(for: provider.normalizedBaseURL, provider: provider) else {
            throw AssistantProviderError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")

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

        let body: Data
        switch provider.wireFormat {
        case .openAICompatible:
            let payload = OpenAIChatRequest(
                model: provider.model,
                messages: [OpenAIChatRequest.Message(role: "system", content: system)]
                    + messages.map { OpenAIChatRequest.Message(role: $0.role.rawValue,
                                                               content: $0.content) },
                stream: true
            )
            body = try JSONEncoder().encode(payload)
        case .anthropic:
            let payload = AnthropicMessageRequest(
                model: provider.model,
                system: system,
                messages: anthropicMessages(from: messages),
                maxTokens: 4096,
                stream: true
            )
            body = try JSONEncoder().encode(payload)
        }

        request.httpBody = body
        return request
    }

    /// Anthropic requires alternating roles and a user first. The conversation
    /// normally satisfies that; merge any consecutive same-role turns so an
    /// interrupted answer cannot break the next request.
    private static func anthropicMessages(from turns: [AssistantChatTurn]) -> [AnthropicMessageRequest.Message] {
        var merged: [AnthropicMessageRequest.Message] = []
        for turn in turns {
            let role = turn.role.rawValue
            if let last = merged.last, last.role == role {
                merged[merged.count - 1] = AnthropicMessageRequest.Message(
                    role: role,
                    content: last.content + "\n\n" + turn.content
                )
            } else {
                merged.append(AnthropicMessageRequest.Message(role: role, content: turn.content))
            }
        }
        if merged.first?.role == "assistant" {
            merged.removeFirst()
        }
        return merged
    }

    static func completionURL(for baseURL: String, provider: AssistantProvider) -> URL? {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let base = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        let endpoint = provider.wireFormat == .anthropic ? "/messages" : "/chat/completions"
        let path = base.hasSuffix(endpoint) ? base : base + endpoint
        guard let url = URL(string: path),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }

    /// Reads one SSE line. OpenAI-compatible providers put text in
    /// `choices[].delta.content`; Anthropic puts it in
    /// `content_block_delta.delta.text`. A non-streaming JSON body is also
    /// accepted as a fallback.
    static func delta(from line: String, provider: AssistantProvider) throws -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let payload: String
        if trimmed.hasPrefix("data:") {
            payload = String(trimmed.dropFirst(5))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if payload == "[DONE]" { return nil }
        } else if trimmed.hasPrefix("{") {
            payload = trimmed
        } else {
            return nil
        }

        guard let data = payload.data(using: .utf8) else { return nil }

        if let error = try? JSONDecoder().decode(StreamError.self, from: data),
           error.error != nil {
            throw AssistantProviderError.invalidResponse
        }

        switch provider.wireFormat {
        case .openAICompatible:
            guard let chunk = try? JSONDecoder().decode(OpenAIChunk.self, from: data),
                  let choice = chunk.choices?.first else {
                return nil
            }
            return nonEmpty(choice.delta?.content)
                ?? nonEmpty(choice.text)
                ?? nonEmpty(choice.message?.content)
        case .anthropic:
            guard let chunk = try? JSONDecoder().decode(AnthropicChunk.self, from: data) else {
                return nil
            }
            if chunk.type == "content_block_delta" {
                return nonEmpty(chunk.delta?.text)
            }
            return nonEmpty(chunk.content?.first?.text)
        }
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let text, !text.isEmpty else { return nil }
        return text
    }
}

private struct OpenAIChatRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }

    let model: String
    let messages: [Message]
    let stream: Bool
}

private struct AnthropicMessageRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }

    let model: String
    let system: String
    let messages: [Message]
    let maxTokens: Int
    let stream: Bool

    enum CodingKeys: String, CodingKey {
        case model
        case system
        case messages
        case maxTokens = "max_tokens"
        case stream
    }
}

private struct OpenAIChunk: Decodable {
    struct Choice: Decodable {
        struct Delta: Decodable {
            let content: String?
        }

        struct Message: Decodable {
            let content: String?
        }

        let delta: Delta?
        let text: String?
        let message: Message?
    }

    let choices: [Choice]?
}

private struct AnthropicChunk: Decodable {
    struct Delta: Decodable {
        let text: String?
    }

    struct Content: Decodable {
        let text: String?
    }

    let type: String?
    let delta: Delta?
    let content: [Content]?
}

private struct StreamError: Decodable {
    struct Body: Decodable {
        let message: String?
    }

    let error: Body?
}
