import Foundation

/// Where a provider runs. Local providers keep note text on this Mac; cloud
/// providers receive it over the network.
enum AssistantProviderKind: String, Codable, CaseIterable, Sendable {
    case local
    case cloud

    var displayName: String {
        switch self {
        case .local: return "On this Mac"
        case .cloud: return "Cloud"
        }
    }

    var systemImage: String {
        switch self {
        case .local: return "desktopcomputer"
        case .cloud: return "cloud"
        }
    }
}

/// The request shape a provider speaks.
enum AssistantWireFormat: String, Codable, Sendable {
    /// The OpenAI `/chat/completions` shape. Ollama, LM Studio, Grok,
    /// DeepSeek, MiniMax, OpenCode, and OpenAI all speak it.
    case openAICompatible
    /// Anthropic's Messages API.
    case anthropic
}

/// One provider the person has configured. The API key is not part of this
/// value; it lives in the Keychain under the provider's id.
struct AssistantProvider: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var name: String
    var kind: AssistantProviderKind
    var wireFormat: AssistantWireFormat
    var baseURL: String
    /// The default model used for this provider. Empty until one is chosen.
    var model: String
    /// Whether the preset expects an API key. A key can still be supplied for
    /// a local provider that needs one.
    var requiresKey: Bool
    var presetID: String?

    init(id: UUID = UUID(),
         name: String,
         kind: AssistantProviderKind,
         wireFormat: AssistantWireFormat,
         baseURL: String,
         model: String = "",
         requiresKey: Bool,
         presetID: String? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.wireFormat = wireFormat
        self.baseURL = baseURL
        self.model = model
        self.requiresKey = requiresKey
        self.presetID = presetID
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The base URL with surrounding space and trailing slashes removed.
    var normalizedBaseURL: String {
        var value = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasSuffix("/") {
            value.removeLast()
        }
        return value
    }

    var host: String {
        guard let url = URL(string: normalizedBaseURL),
              let host = url.host, !host.isEmpty else {
            return normalizedBaseURL
        }
        if let port = url.port {
            return "\(host):\(port)"
        }
        return host
    }

    /// Two letters for the neutral mark beside the provider name. The mark is
    /// decorative; the name is always shown in text.
    var monogram: String {
        let letters = name.filter { $0.isLetter || $0.isNumber }
        guard !letters.isEmpty else { return "?" }
        return String(letters.prefix(2)).uppercased()
    }

    /// The bundled SVG mark for this provider, when one ships.
    var logoName: String? {
        AssistantProviderPreset.logoName(for: presetID)
    }

    func validate() throws {
        guard !trimmedName.isEmpty else {
            throw AssistantProviderValidationError.emptyName
        }
        guard Self.isValidBaseURL(normalizedBaseURL) else {
            throw AssistantProviderValidationError.invalidBaseURL
        }
    }

    static func isValidBaseURL(_ string: String) -> Bool {
        guard let url = URL(string: string),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty else {
            return false
        }
        return true
    }
}

enum AssistantProviderValidationError: LocalizedError, Equatable {
    case emptyName
    case invalidBaseURL

    var errorDescription: String? {
        switch self {
        case .emptyName:
            return "Give the provider a name."
        case .invalidBaseURL:
            return "That base URL isn't valid. Use one that starts with http:// or https://."
        }
    }
}

/// A known provider. Presets fill the fields so adding a provider is one
/// choice and a key, not a form full of URLs.
struct AssistantProviderPreset: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let kind: AssistantProviderKind
    let wireFormat: AssistantWireFormat
    let baseURL: String
    let requiresKey: Bool
    let defaultModel: String
    let systemImage: String

    func makeProvider(identifier: UUID = UUID()) -> AssistantProvider {
        AssistantProvider(id: identifier,
                          name: name,
                          kind: kind,
                          wireFormat: wireFormat,
                          baseURL: baseURL,
                          model: defaultModel,
                          requiresKey: requiresKey,
                          presetID: id)
    }

    /// The bundled mark for a preset, or nil when we have no licensed asset.
    var logoName: String? {
        AssistantProviderPreset.logoName(for: id)
    }

    static func logoName(for presetID: String?) -> String? {
        switch presetID {
        case "openai": return "openai-icon"
        case "anthropic": return "anthropic-icon"
        case "grok": return "grok-icon"
        case "deepseek": return "deepseek-icon"
        case "minimax": return "minimax-icon"
        case "opencode": return "opencode-icon"
        case "ollama": return "ollama"
        case "lmstudio": return "lmstudio"
        default: return nil
        }
    }

    static let ollama = AssistantProviderPreset(
        id: "ollama",
        name: "Ollama",
        kind: .local,
        wireFormat: .openAICompatible,
        baseURL: "http://localhost:11434/v1",
        requiresKey: false,
        defaultModel: "",
        systemImage: "circle.hexagongrid"
    )

    static let lmStudio = AssistantProviderPreset(
        id: "lmstudio",
        name: "LM Studio",
        kind: .local,
        wireFormat: .openAICompatible,
        baseURL: "http://localhost:1234/v1",
        requiresKey: false,
        defaultModel: "",
        systemImage: "desktopcomputer"
    )

    static let openAI = AssistantProviderPreset(
        id: "openai",
        name: "OpenAI",
        kind: .cloud,
        wireFormat: .openAICompatible,
        baseURL: "https://api.openai.com/v1",
        requiresKey: true,
        defaultModel: "",
        systemImage: "sparkles"
    )

    static let anthropic = AssistantProviderPreset(
        id: "anthropic",
        name: "Anthropic",
        kind: .cloud,
        wireFormat: .anthropic,
        baseURL: "https://api.anthropic.com/v1",
        requiresKey: true,
        defaultModel: "",
        systemImage: "text.book.closed"
    )

    static let grok = AssistantProviderPreset(
        id: "grok",
        name: "Grok",
        kind: .cloud,
        wireFormat: .openAICompatible,
        baseURL: "https://api.x.ai/v1",
        requiresKey: true,
        defaultModel: "",
        systemImage: "bolt"
    )

    static let deepSeek = AssistantProviderPreset(
        id: "deepseek",
        name: "DeepSeek",
        kind: .cloud,
        wireFormat: .openAICompatible,
        baseURL: "https://api.deepseek.com/v1",
        requiresKey: true,
        defaultModel: "",
        systemImage: "water.waves"
    )

    static let miniMax = AssistantProviderPreset(
        id: "minimax",
        name: "MiniMax",
        kind: .cloud,
        wireFormat: .openAICompatible,
        baseURL: "https://api.minimax.io/v1",
        requiresKey: true,
        defaultModel: "",
        systemImage: "square.stack.3d.up"
    )

    static let openCode = AssistantProviderPreset(
        id: "opencode",
        name: "OpenCode",
        kind: .cloud,
        wireFormat: .openAICompatible,
        baseURL: "https://opencode.ai/zen/v1",
        requiresKey: true,
        defaultModel: "",
        systemImage: "chevron.left.forwardslash.chevron.right"
    )

    static let custom = AssistantProviderPreset(
        id: "custom",
        name: "Custom Provider",
        kind: .cloud,
        wireFormat: .openAICompatible,
        baseURL: "",
        requiresKey: true,
        defaultModel: "",
        systemImage: "server.rack"
    )

    static let all: [AssistantProviderPreset] = [
        .ollama,
        .lmStudio,
        .openAI,
        .anthropic,
        .grok,
        .deepSeek,
        .miniMax,
        .openCode,
        .custom
    ]

    static func preset(for id: String) -> AssistantProviderPreset? {
        all.first { $0.id == id }
    }
}
