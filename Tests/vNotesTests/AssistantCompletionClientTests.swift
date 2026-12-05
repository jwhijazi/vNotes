import XCTest
@testable import vNotesKit

final class AssistantCompletionClientTests: XCTestCase {
    func testOpenAIRequestBuildsAChatCompletion() throws {
        var provider = AssistantProviderPreset.openAI.makeProvider()
        provider.model = "gpt-test"

        let request = try AssistantCompletionClient.request(
            for: provider,
            apiKey: "sk-test",
            system: "You are helpful.",
            user: "Write about water."
        )

        XCTAssertEqual(request.url?.absoluteString, "https://api.openai.com/v1/chat/completions")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer sk-test")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")

        let body = try JSONDecoder().decode(OpenAIBody.self, from: try XCTUnwrap(request.httpBody))
        XCTAssertEqual(body.model, "gpt-test")
        XCTAssertTrue(body.stream)
        XCTAssertEqual(body.messages.map(\.role), ["system", "user"])
        XCTAssertEqual(body.messages.first?.content, "You are helpful.")
        XCTAssertEqual(body.messages.last?.content, "Write about water.")
    }

    func testAnthropicRequestUsesSystemAndMaxTokens() throws {
        var provider = AssistantProviderPreset.anthropic.makeProvider()
        provider.model = "claude-test"

        let request = try AssistantCompletionClient.request(
            for: provider,
            apiKey: "sk-ant",
            system: "You are helpful.",
            user: "Write about water."
        )

        XCTAssertEqual(request.url?.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "sk-ant")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2023-06-01")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))

        let body = try JSONDecoder().decode(AnthropicBody.self, from: try XCTUnwrap(request.httpBody))
        XCTAssertEqual(body.model, "claude-test")
        XCTAssertEqual(body.system, "You are helpful.")
        XCTAssertEqual(body.maxTokens, 4096)
        XCTAssertTrue(body.stream)
        XCTAssertEqual(body.messages.map(\.role), ["user"])
    }

    func testOpenAIRequestIncludesConversationHistory() throws {
        var provider = AssistantProviderPreset.openAI.makeProvider()
        provider.model = "gpt-test"

        let request = try AssistantCompletionClient.request(
            for: provider,
            apiKey: "sk-test",
            system: "System",
            messages: [
                .init(role: .user, content: "First"),
                .init(role: .assistant, content: "Answer"),
                .init(role: .user, content: "Second")
            ]
        )

        let body = try JSONDecoder().decode(OpenAIBody.self, from: try XCTUnwrap(request.httpBody))
        XCTAssertEqual(body.messages.map(\.role), ["system", "user", "assistant", "user"])
        XCTAssertEqual(body.messages.map(\.content), ["System", "First", "Answer", "Second"])
    }

    func testAnthropicMergesConsecutiveRoles() throws {
        var provider = AssistantProviderPreset.anthropic.makeProvider()
        provider.model = "claude-test"

        let request = try AssistantCompletionClient.request(
            for: provider,
            apiKey: "sk-ant",
            system: "System",
            messages: [
                .init(role: .user, content: "One"),
                .init(role: .user, content: "Two"),
                .init(role: .assistant, content: "A"),
                .init(role: .assistant, content: "B")
            ]
        )

        let body = try JSONDecoder().decode(AnthropicBody.self, from: try XCTUnwrap(request.httpBody))
        XCTAssertEqual(body.messages.map(\.role), ["user", "assistant"])
        XCTAssertEqual(body.messages.map(\.content), ["One\n\nTwo", "A\n\nB"])
    }

    func testOpenAIStreamYieldsTextDeltas() async throws {
        let box = StreamBox()
        let lines = [
            ##"data: {"choices":[{"delta":{"content":"# "}}]}"##,
            ##"data: {"choices":[{"delta":{"content":"Water"}}]}"##,
            ##"data: {"choices":[{"delta":{"content":null}}]}"##,
            "data: [DONE]"
        ]
        let client = AssistantCompletionClient(streamTransport: { request in
            box.set(request)
            return AsyncThrowingStream { continuation in
                lines.forEach { continuation.yield($0) }
                continuation.finish()
            }
        })
        let provider = {
            var p = AssistantProviderPreset.openAI.makeProvider()
            p.model = "gpt-test"
            return p
        }()
        let text = try await collect(client.stream(for: provider,
                                                   apiKey: "sk-test",
                                                   system: "System",
                                                   user: "User"))

        XCTAssertEqual(text, "# Water")
        XCTAssertEqual(box.request?.url?.absoluteString,
                       "https://api.openai.com/v1/chat/completions")
    }

    func testAnthropicStreamYieldsTextDeltas() async throws {
        let lines = [
            "event: message_start",
            ##"data: {"type":"message_start"}"##,
            "event: content_block_delta",
            ##"data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"# "}}"##,
            ##"data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"Water"}}"##,
            "event: message_stop",
            ##"data: {"type":"message_stop"}"##
        ]
        let client = AssistantCompletionClient(streamTransport: { _ in
            AsyncThrowingStream { continuation in
                lines.forEach { continuation.yield($0) }
                continuation.finish()
            }
        })
        let provider = {
            var p = AssistantProviderPreset.anthropic.makeProvider()
            p.model = "claude-test"
            return p
        }()
        let text = try await collect(client.stream(for: provider,
                                                   apiKey: "sk-ant",
                                                   system: "System",
                                                   user: "User"))

        XCTAssertEqual(text, "# Water")
    }

    func testNonStreamingJSONIsAccepted() async throws {
        let openAI = AssistantCompletionClient(streamTransport: { _ in
            AsyncThrowingStream { continuation in
                continuation.yield(##"{"choices":[{"message":{"content":"# Full"}}]}"##)
                continuation.finish()
            }
        })
        let openAIText = try await collect(openAI.stream(
            for: {
                var p = AssistantProviderPreset.openAI.makeProvider()
                p.model = "gpt-test"
                return p
            }(),
            apiKey: "key",
            system: "System",
            user: "User"
        ))
        XCTAssertEqual(openAIText, "# Full")

        let anthropic = AssistantCompletionClient(streamTransport: { _ in
            AsyncThrowingStream { continuation in
                continuation.yield(##"{"content":[{"text":"# Full"}]}"##)
                continuation.finish()
            }
        })
        let anthropicText = try await collect(anthropic.stream(
            for: {
                var p = AssistantProviderPreset.anthropic.makeProvider()
                p.model = "claude-test"
                return p
            }(),
            apiKey: "key",
            system: "System",
            user: "User"
        ))
        XCTAssertEqual(anthropicText, "# Full")
    }

    func testHTTPErrorIsThrown() async {
        let client = AssistantCompletionClient(streamTransport: { _ in
            throw AssistantProviderError.unauthorized
        })

        do {
            _ = try await collect(client.stream(
                for: {
                    var p = AssistantProviderPreset.openAI.makeProvider()
                    p.model = "gpt-test"
                    return p
                }(),
                apiKey: "bad",
                system: "System",
                user: "User"
            ))
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual(error as? AssistantProviderError, .unauthorized)
        }
    }

    func testNetworkErrorNamesTheHost() async {
        let client = AssistantCompletionClient(streamTransport: { _ in
            throw URLError(.cannotConnectToHost)
        })
        let provider = {
            var p = AssistantProviderPreset.lmStudio.makeProvider()
            p.model = "test-model"
            return p
        }()

        do {
            _ = try await collect(client.stream(
                for: provider,
                apiKey: nil,
                system: "System",
                user: "User"
            ))
            XCTFail("Expected an error")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("localhost:1234"))
        }
    }

    func testMissingModelIsRejectedBeforeStreaming() {
        var provider = AssistantProviderPreset.openAI.makeProvider()
        provider.model = "  "

        XCTAssertThrowsError(try AssistantCompletionClient.request(
            for: provider,
            apiKey: "key",
            system: "System",
            user: "User"
        )) { error in
            XCTAssertEqual(error as? AssistantProviderError, .missingModel)
        }
    }

    func testCompletionPathIsNotAppendedTwice() {
        let provider = AssistantProviderPreset.openAI.makeProvider()
        let url = AssistantCompletionClient.completionURL(
            for: "https://example.com/v1/chat/completions",
            provider: provider
        )
        XCTAssertEqual(url?.absoluteString,
                       "https://example.com/v1/chat/completions")
    }

    private func collect(_ stream: AsyncThrowingStream<String, Error>) async throws -> String {
        var text = ""
        for try await delta in stream {
            text += delta
        }
        return text
    }
}

private struct OpenAIBody: Decodable {
    struct Message: Decodable {
        let role: String
        let content: String
    }

    let model: String
    let messages: [Message]
    let stream: Bool
}

private struct AnthropicBody: Decodable {
    struct Message: Decodable {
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

private final class StreamBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: URLRequest?

    var request: URLRequest? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func set(_ request: URLRequest) {
        lock.lock()
        stored = request
        lock.unlock()
    }
}
