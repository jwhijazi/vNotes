import XCTest
@testable import vNotesKit

final class AssistantProviderClientTests: XCTestCase {
    func testOpenAIRequestUsesBearerAndModelsPath() async throws {
        let box = RequestBox()
        let client = AssistantProviderClient { request in
            box.set(request)
            return Self.response(for: request,
                                 status: 200,
                                 body: #"{"object":"list","data":[{"id":"b"},{"id":"a"},{"id":"a"}]}"#)
        }
        let provider = AssistantProviderPreset.openAI.makeProvider()

        let models = try await client.fetchModels(for: provider, apiKey: "sk-test")

        XCTAssertEqual(models, ["a", "b"])
        XCTAssertEqual(box.request?.url?.absoluteString, "https://api.openai.com/v1/models")
        XCTAssertEqual(box.request?.httpMethod, "GET")
        XCTAssertEqual(box.request?.value(forHTTPHeaderField: "Authorization"), "Bearer sk-test")
    }

    func testAnthropicUsesItsOwnHeaders() async throws {
        let box = RequestBox()
        let client = AssistantProviderClient { request in
            box.set(request)
            return Self.response(for: request,
                                 status: 200,
                                 body: #"{"data":[{"id":"claude-sonnet"},{"id":"claude-haiku"}]}"#)
        }
        let provider = AssistantProviderPreset.anthropic.makeProvider()

        let models = try await client.fetchModels(for: provider, apiKey: "sk-ant")

        XCTAssertEqual(models, ["claude-haiku", "claude-sonnet"])
        XCTAssertEqual(box.request?.url?.absoluteString, "https://api.anthropic.com/v1/models")
        XCTAssertEqual(box.request?.value(forHTTPHeaderField: "x-api-key"), "sk-ant")
        XCTAssertEqual(box.request?.value(forHTTPHeaderField: "anthropic-version"), "2023-06-01")
        XCTAssertNil(box.request?.value(forHTTPHeaderField: "Authorization"))
    }

    func testALocalProviderSendsNoAuthorizationHeader() async throws {
        let box = RequestBox()
        let client = AssistantProviderClient { request in
            box.set(request)
            return Self.response(for: request,
                                 status: 200,
                                 body: #"{"data":[{"id":"llama3.2"}]}"#)
        }
        let provider = AssistantProviderPreset.ollama.makeProvider()

        _ = try await client.fetchModels(for: provider, apiKey: nil)

        XCTAssertNil(box.request?.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(box.request?.url?.absoluteString, "http://localhost:11434/v1/models")
    }

    func testOllamaStyleModelsAreReadToo() async throws {
        let client = AssistantProviderClient { request in
            Self.response(for: request,
                          status: 200,
                          body: #"{"models":[{"name":"qwen2.5"},{"name":"llama3.2"}]}"#)
        }
        let models = try await client.fetchModels(for: AssistantProviderPreset.ollama.makeProvider(),
                                                  apiKey: nil)
        XCTAssertEqual(models, ["llama3.2", "qwen2.5"])
    }

    func testAnEmptyModelListIsNotAnError() async throws {
        let client = AssistantProviderClient { request in
            Self.response(for: request, status: 200, body: #"{"data":[]}"#)
        }
        let models = try await client.fetchModels(for: AssistantProviderPreset.openAI.makeProvider(),
                                                  apiKey: "key")
        XCTAssertTrue(models.isEmpty)
    }

    func testUnauthorizedIsAPlainMessage() async {
        let client = AssistantProviderClient { request in
            Self.response(for: request, status: 401, body: "{}")
        }

        do {
            _ = try await client.fetchModels(for: AssistantProviderPreset.openAI.makeProvider(),
                                             apiKey: "bad")
            XCTFail("Expected an unauthorized error")
        } catch {
            XCTAssertEqual(error as? AssistantProviderError, .unauthorized)
            XCTAssertTrue(error.localizedDescription.contains("rejected the API key"))
        }
    }

    func testNotFoundSuggestsTypingAModelName() async {
        var provider = AssistantProviderPreset.custom.makeProvider()
        provider.baseURL = "https://example.com/v1"
        let client = AssistantProviderClient { request in
            Self.response(for: request, status: 404, body: "{}")
        }

        do {
            _ = try await client.fetchModels(for: provider, apiKey: "key")
            XCTFail("Expected a not found error")
        } catch {
            XCTAssertEqual(error as? AssistantProviderError, .notFound)
            XCTAssertTrue(error.localizedDescription.contains("Enter a model name"))
        }
    }

    func testRateLimitAndServerErrorsAreMapped() async {
        let limited = AssistantProviderClient { request in
            Self.response(for: request, status: 429, body: "{}")
        }
        do {
            _ = try await limited.fetchModels(for: AssistantProviderPreset.openAI.makeProvider(),
                                              apiKey: "key")
            XCTFail("Expected a rate limit error")
        } catch {
            XCTAssertEqual(error as? AssistantProviderError, .rateLimited)
        }

        let broken = AssistantProviderClient { request in
            Self.response(for: request, status: 503, body: "{}")
        }
        do {
            _ = try await broken.fetchModels(for: AssistantProviderPreset.openAI.makeProvider(),
                                             apiKey: "key")
            XCTFail("Expected a server error")
        } catch {
            XCTAssertEqual(error as? AssistantProviderError, .server(503))
            XCTAssertFalse(error.localizedDescription.contains("503"))
            XCTAssertTrue(error.localizedDescription.contains("had a problem"))
        }
    }

    func testConnectionRefusedNamesTheHost() async {
        let client = AssistantProviderClient { _ in
            throw URLError(.cannotConnectToHost)
        }

        do {
            _ = try await client.fetchModels(for: AssistantProviderPreset.ollama.makeProvider(),
                                             apiKey: nil)
            XCTFail("Expected a connection error")
        } catch {
            let message = error.localizedDescription
            XCTAssertTrue(message.contains("Ollama"))
            XCTAssertTrue(message.contains("localhost:11434"))
            XCTAssertTrue(message.contains("Is it running?"))
        }
    }

    func testOfflineMessageNamesBothKindsOfProvider() async {
        let client = AssistantProviderClient { _ in
            throw URLError(.notConnectedToInternet)
        }

        do {
            _ = try await client.fetchModels(for: AssistantProviderPreset.openAI.makeProvider(),
                                             apiKey: "key")
            XCTFail("Expected an offline error")
        } catch {
            let message = error.localizedDescription
            XCTAssertTrue(message.contains("offline"))
            XCTAssertTrue(message.contains("Cloud providers"))
            XCTAssertTrue(message.contains("local providers still work"))
        }
    }

    func testCompletionNotFoundNamesTheModel() {
        XCTAssertThrowsError(try AssistantProviderClient.checkCompletion(status: 404)) { error in
            XCTAssertEqual(error as? AssistantProviderError, .modelUnavailable)
            XCTAssertTrue(error.localizedDescription.contains("model isn't available"))
        }
    }

    func testInvalidBaseURLIsRejected() async {
        var provider = AssistantProviderPreset.custom.makeProvider()
        provider.baseURL = "ftp://example.com/v1"
        let client = AssistantProviderClient { _ in
            XCTFail("No request should be made")
            throw URLError(.badURL)
        }

        do {
            _ = try await client.fetchModels(for: provider, apiKey: "key")
            XCTFail("Expected an invalid URL error")
        } catch {
            XCTAssertEqual(error as? AssistantProviderError, .invalidURL)
        }
    }

    func testModelsPathIsNotAppendedTwice() {
        XCTAssertEqual(AssistantProviderClient.modelsURL(for: "https://example.com/v1/models")?.absoluteString,
                       "https://example.com/v1/models")
        XCTAssertEqual(AssistantProviderClient.modelsURL(for: "https://example.com/v1/")?.absoluteString,
                       "https://example.com/v1/models")
    }

    private static func response(for request: URLRequest,
                                 status: Int,
                                 body: String) -> (Data, HTTPURLResponse) {
        let response = HTTPURLResponse(url: request.url!,
                                       statusCode: status,
                                       httpVersion: nil,
                                       headerFields: nil)!
        return (Data(body.utf8), response)
    }
}

/// Collects the request the client sends without sharing mutable state.
private final class RequestBox: @unchecked Sendable {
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
