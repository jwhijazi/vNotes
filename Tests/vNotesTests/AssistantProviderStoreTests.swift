import XCTest
@testable import vNotesKit

@MainActor
final class AssistantProviderStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var secrets: TestSecretStore!

    override func setUp() async throws {
        suiteName = "vNotesAssistantTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        secrets = TestSecretStore()
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        secrets = nil
        suiteName = nil
    }

    func testSavingAProviderStoresTheKeyAndBecomesTheDefault() throws {
        let store = makeStore()
        let provider = AssistantProviderPreset.openAI.makeProvider()

        try store.save(provider, apiKey: "sk-test")

        XCTAssertEqual(store.providers.count, 1)
        XCTAssertEqual(store.providers.first?.name, "OpenAI")
        XCTAssertEqual(store.defaultProviderID, provider.id)
        XCTAssertEqual(store.apiKey(for: provider), "sk-test")
        XCTAssertTrue(store.hasSavedKey(for: provider))
    }

    func testProviderAndKeySurviveANewStore() throws {
        let provider = AssistantProviderPreset.ollama.makeProvider()
        try makeStore().save(provider, apiKey: "local-key")

        let reloaded = makeStore()

        XCTAssertEqual(reloaded.providers.count, 1)
        XCTAssertEqual(reloaded.providers.first?.name, "Ollama")
        XCTAssertEqual(reloaded.defaultProvider?.name, "Ollama")
        XCTAssertEqual(reloaded.apiKey(for: provider), "local-key")
        XCTAssertTrue(reloaded.hasSavedKey(for: provider))
    }

    func testSavingTheSameProviderUpdatesItInsteadOfDuplicating() throws {
        let store = makeStore()
        var provider = AssistantProviderPreset.openAI.makeProvider()
        try store.save(provider, apiKey: "first")

        provider.model = "gpt-4o-mini"
        provider.name = "OpenAI (work)"
        try store.save(provider, apiKey: "second")

        XCTAssertEqual(store.providers.count, 1)
        XCTAssertEqual(store.providers.first?.model, "gpt-4o-mini")
        XCTAssertEqual(store.providers.first?.name, "OpenAI (work)")
        XCTAssertEqual(store.apiKey(for: provider), "second")
    }

    func testSavingTrimsTheNameAddressAndModel() throws {
        let store = makeStore()
        var provider = AssistantProviderPreset.openAI.makeProvider()
        provider.name = "  OpenAI  "
        provider.baseURL = "https://api.openai.com/v1/  "
        provider.model = "  gpt-4o-mini  "

        try store.save(provider, apiKey: "key")

        XCTAssertEqual(store.providers.first?.name, "OpenAI")
        XCTAssertEqual(store.providers.first?.baseURL, "https://api.openai.com/v1")
        XCTAssertEqual(store.providers.first?.model, "gpt-4o-mini")
    }

    func testAnEmptyKeyKeepsTheSavedKey() throws {
        let store = makeStore()
        let provider = AssistantProviderPreset.openAI.makeProvider()

        try store.save(provider, apiKey: "sk-test")
        try store.save(provider, apiKey: "   ")

        XCTAssertEqual(store.apiKey(for: provider), "sk-test")
        XCTAssertTrue(store.hasSavedKey(for: provider))
    }

    func testRemovingTheSavedKeyKeepsTheProvider() throws {
        let store = makeStore()
        let provider = AssistantProviderPreset.openAI.makeProvider()
        try store.save(provider, apiKey: "sk-test")

        store.removeAPIKey(for: provider)

        XCTAssertNil(store.apiKey(for: provider))
        XCTAssertFalse(store.hasSavedKey(for: provider))
        XCTAssertEqual(store.providers.count, 1)
    }

    func testRemovingTheDefaultProviderPicksAnotherAndDeletesTheKey() throws {
        let store = makeStore()
        let openAI = AssistantProviderPreset.openAI.makeProvider()
        let ollama = AssistantProviderPreset.ollama.makeProvider()

        try store.save(openAI, apiKey: "sk-test")
        try store.save(ollama, apiKey: "")
        store.setDefaultProvider(openAI.id)

        store.remove(openAI)

        XCTAssertEqual(store.providers.count, 1)
        XCTAssertEqual(store.defaultProviderID, ollama.id)
        XCTAssertNil(try secrets.secret(for: openAI.id.uuidString))
    }

    func testRemovingTheLastProviderClearsTheDefault() throws {
        let store = makeStore()
        let provider = AssistantProviderPreset.ollama.makeProvider()
        try store.save(provider, apiKey: "")

        store.remove(provider)

        XCTAssertTrue(store.providers.isEmpty)
        XCTAssertNil(store.defaultProviderID)
    }

    func testChoosingAnUnknownDefaultFallsBackToTheFirstProvider() throws {
        let store = makeStore()
        try store.save(AssistantProviderPreset.ollama.makeProvider(), apiKey: "")

        store.setDefaultProvider(UUID())

        XCTAssertEqual(store.defaultProvider?.presetID, "ollama")
    }

    func testInvalidProviderIsRejectedBeforeItIsStored() {
        let store = makeStore()
        var provider = AssistantProviderPreset.custom.makeProvider()
        provider.baseURL = "not a url"

        XCTAssertThrowsError(try store.save(provider, apiKey: "key"))
        XCTAssertTrue(store.providers.isEmpty)
    }

    private func makeStore() -> AssistantProviderStore {
        AssistantProviderStore(defaults: defaults, secrets: secrets)
    }
}

/// A key store that never touches the person's real Keychain.
private final class TestSecretStore: SecretStore, @unchecked Sendable {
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
        if let secret, !secret.isEmpty {
            values[id] = secret
        } else {
            values[id] = nil
        }
    }
}
