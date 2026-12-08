import Foundation

/// A search service the person can connect with their own API key.
enum WebSearchProvider: String, CaseIterable, Codable, Identifiable, Sendable {
    case brave
    case tavily
    case serpapi
    case bing
    case exa

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .brave: return "Brave Search"
        case .tavily: return "Tavily"
        case .serpapi: return "SerpApi"
        case .bing: return "Bing"
        case .exa: return "Exa"
        }
    }

    var systemImage: String {
        switch self {
        case .brave: return "shield.lefthalf.filled"
        case .tavily: return "bird"
        case .serpapi: return "magnifyingglass"
        case .bing: return "b.circle"
        case .exa: return "sparkles"
        }
    }

    /// The bundled brand mark in `Assistant/Logos`. SerpApi has no logo in
    /// the svglogos.dev catalog, so it uses `systemImage` instead.
    var logoName: String? {
        switch self {
        case .brave: return "brave"
        case .tavily: return "tavily"
        case .serpapi: return nil
        case .bing: return "bing"
        case .exa: return "exa-icon"
        }
    }

    /// Where the person creates an API key. Opened from Assistant Settings.
    var signupURL: URL? {
        switch self {
        case .brave: return URL(string: "https://api.search.brave.com/app/keys")
        case .tavily: return URL(string: "https://app.tavily.com/home")
        case .serpapi: return URL(string: "https://serpapi.com/manage-api-key")
        case .bing: return URL(string: "https://portal.azure.com/")
        case .exa: return URL(string: "https://dashboard.exa.ai/api-keys")
        }
    }
}
