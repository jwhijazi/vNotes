import XCTest
@testable import vNotesKit

@MainActor
final class WebAccessStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var secrets: WebTestSecretStore!

    override func setUp() async throws {
        suiteName = "vNotesWebAccess-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        secrets = WebTestSecretStore()
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        secrets = nil
        suiteName = nil
    }

    func testSavingAKeyStoresIt() throws {
        let store = makeStore()

        try store.saveKey("brave-key", for: .brave)

        XCTAssertTrue(store.hasSavedKey(for: .brave))
        XCTAssertEqual(store.apiKey(for: .brave), "brave-key")
    }

    func testKeyAndProviderSurviveANewStore() throws {
        let first = makeStore()
        first.searchProvider = .exa
        try first.saveKey("exa-key", for: .exa)

        let reloaded = makeStore()

        XCTAssertEqual(reloaded.searchProvider, .exa)
        XCTAssertTrue(reloaded.hasSavedKey(for: .exa))
        XCTAssertEqual(reloaded.apiKey(for: .exa), "exa-key")
    }

    func testRemovingAKeyKeepsTheProviderChoice() throws {
        let store = makeStore()
        store.searchProvider = .tavily
        try store.saveKey("tavily-key", for: .tavily)

        store.removeKey(for: .tavily)

        XCTAssertFalse(store.hasSavedKey(for: .tavily))
        XCTAssertNil(store.apiKey(for: .tavily))
        XCTAssertEqual(store.searchProvider, .tavily)
    }

    func testAnEmptyKeyRemovesTheSavedKey() throws {
        let store = makeStore()
        try store.saveKey("brave-key", for: .brave)

        try store.saveKey("   ", for: .brave)

        XCTAssertFalse(store.hasSavedKey(for: .brave))
        XCTAssertNil(store.apiKey(for: .brave))
    }

    func testTheDefaultProviderIsBrave() {
        XCTAssertEqual(makeStore().searchProvider, .brave)
    }

    func testReadingASavedKeySucceeds() throws {
        let store = makeStore()
        try store.saveKey("brave-key", for: .brave)

        guard case .success(let key)? = store.apiKeyResult(for: .brave) else {
            return XCTFail("expected a readable key")
        }
        XCTAssertEqual(key, "brave-key")
    }

    func testReadingAMissingKeyHasNoResult() {
        XCTAssertNil(makeStore().apiKeyResult(for: .brave))
    }

    func testAKeychainAccessErrorIsReported() throws {
        let store = WebAccessStore(defaults: defaults,
                                   secrets: WebReadFailingSecretStore())
        try store.saveKey("brave-key", for: .brave)

        guard case .failure? = store.apiKeyResult(for: .brave) else {
            return XCTFail("expected a failure")
        }
    }

    private func makeStore() -> WebAccessStore {
        WebAccessStore(defaults: defaults, secrets: secrets)
    }
}

/// Saves keys but refuses to read them, like a denied Keychain prompt.
private final class WebReadFailingSecretStore: SecretStore, @unchecked Sendable {
    func secret(for id: String) throws -> String? {
        throw KeychainError(status: -25293)
    }

    func setSecret(_ secret: String?, for id: String) throws {}
}

private final class WebTestSecretStore: SecretStore, @unchecked Sendable {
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
