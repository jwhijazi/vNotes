import Combine
import Foundation

/// The web-search settings: which provider is selected, and which API keys are
/// saved. Non-secret fields live in `UserDefaults`; each key lives in the
/// Keychain under the provider's name.
@MainActor
final class WebAccessStore: ObservableObject {
    static let shared = WebAccessStore()

    @Published private(set) var providerIDsWithKeys: Set<String> = []
    @Published var searchProvider: WebSearchProvider {
        didSet { defaults.set(searchProvider.rawValue, forKey: Key.searchProvider) }
    }

    private let defaults: UserDefaults
    private let secrets: SecretStore

    private enum Key {
        static let searchProvider = "vnotes.web.searchProvider"
        static let keyedProviders = "vnotes.web.keyedProviders"
    }

    init(defaults: UserDefaults = .standard,
         secrets: SecretStore = KeychainSecretStore(service: "com.vnotes.app.websearch")) {
        self.defaults = defaults
        self.secrets = secrets

        let saved = defaults.string(forKey: Key.searchProvider)
        searchProvider = saved.flatMap(WebSearchProvider.init(rawValue:)) ?? .brave
        providerIDsWithKeys = Set(defaults.stringArray(forKey: Key.keyedProviders) ?? [])
    }

    /// An empty key removes any saved key for that provider.
    func saveKey(_ key: String, for provider: WebSearchProvider) throws {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            removeKey(for: provider)
            return
        }
        try secrets.setSecret(trimmed, for: provider.rawValue)
        providerIDsWithKeys.insert(provider.rawValue)
        persistKeyedProviders()
    }

    func removeKey(for provider: WebSearchProvider) {
        try? secrets.setSecret(nil, for: provider.rawValue)
        providerIDsWithKeys.remove(provider.rawValue)
        persistKeyedProviders()
    }

    func apiKey(for provider: WebSearchProvider) -> String? {
        try? secrets.secret(for: provider.rawValue)
    }

    /// Reads a saved key without hiding access errors. `nil` means no key was
    /// saved; `.failure` means macOS refused to release the key, for example
    /// when the Keychain prompt was denied.
    func apiKeyResult(for provider: WebSearchProvider) -> Result<String, Error>? {
        guard hasSavedKey(for: provider) else { return nil }
        do {
            guard let key = try secrets.secret(for: provider.rawValue) else {
                return nil
            }
            return .success(key)
        } catch {
            return .failure(error)
        }
    }

    /// Whether a key exists without reading the Keychain, so opening Settings
    /// never prompts for the login password.
    func hasSavedKey(for provider: WebSearchProvider) -> Bool {
        providerIDsWithKeys.contains(provider.rawValue)
    }

    private func persistKeyedProviders() {
        defaults.set(providerIDsWithKeys.sorted(), forKey: Key.keyedProviders)
    }
}
