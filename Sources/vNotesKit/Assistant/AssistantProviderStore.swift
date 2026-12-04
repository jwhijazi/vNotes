import Combine
import Foundation

/// The configured Assistant providers. Non-secret fields live in
/// `UserDefaults`; each API key lives in the Keychain under the provider id.
@MainActor
final class AssistantProviderStore: ObservableObject {
    static let shared = AssistantProviderStore()

    @Published private(set) var providers: [AssistantProvider] = []
    @Published private(set) var providerIDsWithKeys: Set<String> = []
    @Published private(set) var defaultProviderID: UUID? {
        didSet { persistDefaultProvider() }
    }

    private let defaults: UserDefaults
    private let secrets: SecretStore

    private enum Key {
        static let providers = "vnotes.assistant.providers"
        static let defaultProvider = "vnotes.assistant.defaultProvider"
        static let keyedProviders = "vnotes.assistant.keyedProviders"
    }

    init(defaults: UserDefaults = .standard,
         secrets: SecretStore = KeychainSecretStore()) {
        self.defaults = defaults
        self.secrets = secrets
        load()
    }

    var defaultProvider: AssistantProvider? {
        guard let id = defaultProviderID else { return nil }
        return providers.first { $0.id == id }
    }

    /// Adds or replaces a provider and stores its key. An empty key deletes
    /// any saved key for that provider.
    func save(_ provider: AssistantProvider, apiKey: String) throws {
        var cleaned = provider
        cleaned.name = provider.trimmedName
        cleaned.baseURL = provider.normalizedBaseURL
        cleaned.model = provider.model.trimmingCharacters(in: .whitespacesAndNewlines)
        try cleaned.validate()

        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            try secrets.setSecret(key, for: cleaned.id.uuidString)
            providerIDsWithKeys.insert(cleaned.id.uuidString)
        }

        if let index = providers.firstIndex(where: { $0.id == cleaned.id }) {
            providers[index] = cleaned
        } else {
            providers.append(cleaned)
        }
        if defaultProviderID == nil || !providers.contains(where: { $0.id == defaultProviderID }) {
            defaultProviderID = cleaned.id
        }
        persistProviders()
        persistKeyedProviders()
    }

    func remove(_ provider: AssistantProvider) {
        providers.removeAll { $0.id == provider.id }
        try? secrets.setSecret(nil, for: provider.id.uuidString)
        providerIDsWithKeys.remove(provider.id.uuidString)
        if defaultProviderID == provider.id || !providers.contains(where: { $0.id == defaultProviderID }) {
            defaultProviderID = providers.first?.id
        }
        persistProviders()
        persistKeyedProviders()
    }

    /// Deletes the saved key but keeps the provider. The person can enter a
    /// new key the next time they edit it.
    func removeAPIKey(for provider: AssistantProvider) {
        try? secrets.setSecret(nil, for: provider.id.uuidString)
        providerIDsWithKeys.remove(provider.id.uuidString)
        persistKeyedProviders()
    }

    func setDefaultProvider(_ id: UUID?) {
        if let id, providers.contains(where: { $0.id == id }) {
            defaultProviderID = id
        } else {
            defaultProviderID = providers.first?.id
        }
    }

    func apiKey(for provider: AssistantProvider) -> String? {
        do {
            return try secrets.secret(for: provider.id.uuidString)
        } catch {
            return nil
        }
    }

    /// Whether a key is saved, without reading the Keychain. The editor asks
    /// this so opening it never prompts for the login password.
    func hasSavedKey(for provider: AssistantProvider) -> Bool {
        providerIDsWithKeys.contains(provider.id.uuidString)
    }

    private func load() {
        if let data = defaults.data(forKey: Key.providers),
           let decoded = try? JSONDecoder().decode([AssistantProvider].self, from: data) {
            providers = decoded
        }

        if let keyed = defaults.stringArray(forKey: Key.keyedProviders) {
            providerIDsWithKeys = Set(keyed)
        }

        let savedID = defaults.string(forKey: Key.defaultProvider).flatMap(UUID.init(uuidString:))
        if let savedID, providers.contains(where: { $0.id == savedID }) {
            defaultProviderID = savedID
        } else {
            defaultProviderID = providers.first?.id
        }
    }

    private func persistProviders() {
        guard let data = try? JSONEncoder().encode(providers) else { return }
        defaults.set(data, forKey: Key.providers)
    }

    private func persistKeyedProviders() {
        defaults.set(Array(providerIDsWithKeys).sorted(), forKey: Key.keyedProviders)
    }

    private func persistDefaultProvider() {
        if let defaultProviderID {
            defaults.set(defaultProviderID.uuidString, forKey: Key.defaultProvider)
        } else {
            defaults.removeObject(forKey: Key.defaultProvider)
        }
    }
}
