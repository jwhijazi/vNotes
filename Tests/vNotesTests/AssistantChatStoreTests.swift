import Combine
import XCTest
@testable import vNotesKit

@MainActor
final class AssistantChatStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var secrets: ChatSecretStore!
    private var providers: AssistantProviderStore!

    override func setUp() async throws {
        suiteName = "vNotesAssistantChat-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        secrets = ChatSecretStore()
        providers = AssistantProviderStore(defaults: defaults, secrets: secrets)

        var provider = AssistantProviderPreset.lmStudio.makeProvider()
        provider.model = "test-model"
        try providers.save(provider, apiKey: "")
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        providers = nil
        secrets = nil
        suiteName = nil
    }

    func testSendStreamsTheAnswer() async {
        let chat = AssistantChatStore(providers: providers,
                                      client: fakeClient(["Hello", " there"]))
        let id = UUID()

        XCTAssertTrue(chat.send(documentID: id,
                                title: "Notes",
                                context: context(for: "A note"),
                                prompt: "What is this?"))

        await waitForAnswer(chat, id, "Hello there")

        let messages = chat.messages(for: id)
        XCTAssertEqual(messages.count, 2)
        XCTAssertEqual(messages.first?.role, .user)
        XCTAssertEqual(messages.first?.text, "What is this?")
        XCTAssertEqual(messages.last?.role, .assistant)
        XCTAssertEqual(messages.last?.text, "Hello there")
        XCTAssertFalse(chat.isStreaming(id))
    }

    func testStopKeepsThePartialAnswer() async {
        let chat = AssistantChatStore(providers: providers,
                                      client: hangingClient("Part"))
        let id = UUID()

        XCTAssertTrue(chat.send(documentID: id,
                                title: "Notes",
                                context: context(for: "A note"),
                                prompt: "Explain."))

        await waitForAnswer(chat, id, "Part")
        chat.stop(id)
        await waitUntilStopped(chat, id)

        XCTAssertEqual(chat.messages(for: id).last?.text, "Part")
        XCTAssertEqual(chat.status(for: id), "Stopped.")
        XCTAssertFalse(chat.isStreaming(id))
    }

    func testSendFailsWithoutAProvider() {
        if let provider = providers.providers.first {
            providers.remove(provider)
        }
        let chat = AssistantChatStore(providers: providers, client: fakeClient([]))
        let id = UUID()

        XCTAssertFalse(chat.send(documentID: id,
                                 title: "Notes",
                                 context: context(for: "A note"),
                                 prompt: "Question?"))
        XCTAssertEqual(chat.error(for: id), "Add a provider in Assistant Settings.")
        XCTAssertTrue(chat.messages(for: id).isEmpty)
    }

    func testSecondQuestionSendsTheConversationHistory() async throws {
        let box = ChatRequestBox()
        let client = AssistantCompletionClient(streamTransport: { request in
            let index = box.append(request)
            let text = index == 0 ? "First" : "Second"
            return AsyncThrowingStream { continuation in
                continuation.yield(openAILine(text))
                continuation.finish()
            }
        })
        let chat = AssistantChatStore(providers: providers, client: client)
        let id = UUID()

        XCTAssertTrue(chat.send(documentID: id,
                                title: "Notes",
                                context: context(for: "The note body."),
                                prompt: "First question?"))
        await waitForAnswer(chat, id, "First")

        XCTAssertTrue(chat.send(documentID: id,
                                title: "Notes",
                                context: context(for: "The note body."),
                                prompt: "Second question?"))
        await waitForAnswer(chat, id, "Second")

        let requests = box.requests
        XCTAssertEqual(requests.count, 2)
        let body = try JSONDecoder().decode(ChatOpenAIBody.self,
                                            from: try XCTUnwrap(requests[1].httpBody))
        XCTAssertEqual(body.messages.map(\.role), ["system", "user", "assistant", "user"])
        XCTAssertEqual(body.messages[2].content, "First")
        XCTAssertEqual(body.messages[3].content, "Second question?")
        XCTAssertTrue(body.messages[0].content.contains("The note body."))
    }

    func testClearRemovesTheConversation() async {
        let chat = AssistantChatStore(providers: providers,
                                      client: fakeClient(["Answer"]))
        let id = UUID()

        XCTAssertTrue(chat.send(documentID: id,
                                title: "Notes",
                                context: context(for: "A note"),
                                prompt: "Question?"))
        await waitForAnswer(chat, id, "Answer")

        chat.clear(id)
        XCTAssertTrue(chat.messages(for: id).isEmpty)
        XCTAssertNil(chat.error(for: id))
        XCTAssertNil(chat.status(for: id))
    }

    // MARK: - Helpers

    private func context(for note: String) -> AssistantContext {
        AssistantContext.make(selection: nil, note: note)
    }

    private func fakeClient(_ chunks: [String]) -> AssistantCompletionClient {
        AssistantCompletionClient(streamTransport: { _ in
            AsyncThrowingStream { continuation in
                for chunk in chunks {
                    continuation.yield(openAILine(chunk))
                }
                continuation.finish()
            }
        })
    }

    private func hangingClient(_ firstChunk: String) -> AssistantCompletionClient {
        AssistantCompletionClient(streamTransport: { _ in
            AsyncThrowingStream { continuation in
                continuation.yield(openAILine(firstChunk))
                continuation.onTermination = { _ in }
            }
        })
    }

    private func waitForAnswer(_ chat: AssistantChatStore,
                               _ id: UUID,
                               _ text: String) async {
        let expectation = expectation(description: "answer")
        let cancellable = chat.$messagesByDocument.sink { map in
            if map[id]?.last?.text == text {
                expectation.fulfill()
            }
        }
        await fulfillment(of: [expectation], timeout: 2)
        cancellable.cancel()
    }

    private func waitUntilStopped(_ chat: AssistantChatStore, _ id: UUID) async {
        let expectation = expectation(description: "stopped")
        let cancellable = chat.$streamingDocumentID.sink { streaming in
            if streaming != id {
                expectation.fulfill()
            }
        }
        await fulfillment(of: [expectation], timeout: 2)
        cancellable.cancel()
    }
}

private struct ChatOpenAIBody: Decodable {
    struct Message: Decodable {
        let role: String
        let content: String
    }

    let messages: [Message]
}

private final class ChatRequestBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [URLRequest] = []

    var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func append(_ request: URLRequest) -> Int {
        lock.lock()
        defer { lock.unlock() }
        stored.append(request)
        return stored.count - 1
    }
}

private final class ChatSecretStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String] = [:]

    func secret(for id: String) throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return values[id]
    }

    func setSecret(_ secret: String?, for id: String) throws {
        lock.lock()
        defer { lock.unlock() }
        values[id] = secret
    }
}

private func openAILine(_ text: String) -> String {
    let escaped = text
        .replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
    return "data: {\"choices\":[{\"delta\":{\"content\":\"\(escaped)\"}}]}"
}
