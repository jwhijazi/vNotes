import Foundation

/// One voice the person can read a note with.
///
/// The names match the Kokoro voice packs. The list is fixed here so the
/// Settings tab works before the model is downloaded.
public struct SpeechVoice: Identifiable, Hashable, Sendable {
    /// The Kokoro voice identifier, for example `af_heart`.
    public let id: String
    /// The name shown in Settings.
    public let name: String
    /// The accent, shown under the name.
    public let accent: String
    /// The language the voice reads.
    public let language: String

    public init(id: String, name: String, accent: String, language: String = "en-US") {
        self.id = id
        self.name = name
        self.accent = accent
        self.language = language
    }

    /// The language code without the region, so `en-US` and `en-GB` both
    /// match the English language.
    public var languageCode: String {
        language.split(separator: "-").first.map(String.init)?.lowercased()
            ?? language.lowercased()
    }

    /// Reads a Phonon voice name such as `fr-FR · Coralie` into the fields the
    /// Settings picker shows. The exporter names each voice after its file, so
    /// the language and the display name travel with the model.
    public static func phononVoice(id: String) -> SpeechVoice {
        let parts = id.components(separatedBy: " · ")
        let locale = (parts.first ?? id).trimmingCharacters(in: .whitespaces)
        let name = parts.count > 1
            ? parts[1].trimmingCharacters(in: .whitespaces)
            : id
        let code = locale.split(separator: "-").first.map(String.init)?.lowercased()
            ?? locale.lowercased()
        return SpeechVoice(id: id,
                           name: name,
                           accent: localeName(locale) ?? SpeechLanguage.displayName(for: code),
                           language: code)
    }

    private static func localeName(_ locale: String) -> String? {
        switch locale.lowercased() {
        case "en-us": return "American"
        case "en-gb": return "British"
        case "fr-fr": return "French"
        case "de-de": return "German"
        case "es-es": return "Spanish (Spain)"
        case "es-mx": return "Spanish (Mexico)"
        case "pt-br": return "Portuguese (Brazil)"
        case "ar": return "Arabic"
        default: return nil
        }
    }
}

public enum SpeechVoiceCatalog {
    /// Every voice vNotes offers.
    ///
    /// The identifiers are the Kokoro voice pack names. English voices come
    /// first because they are the ones the app reads notes in.
    public static let all: [SpeechVoice] = [
        SpeechVoice(id: "af_heart", name: "Heart", accent: "American"),
        SpeechVoice(id: "af_bella", name: "Bella", accent: "American"),
        SpeechVoice(id: "af_nicole", name: "Nicole", accent: "American"),
        SpeechVoice(id: "af_sarah", name: "Sarah", accent: "American"),
        SpeechVoice(id: "af_sky", name: "Sky", accent: "American"),
        SpeechVoice(id: "af_nova", name: "Nova", accent: "American"),
        SpeechVoice(id: "af_kore", name: "Kore", accent: "American"),
        SpeechVoice(id: "af_alloy", name: "Alloy", accent: "American"),
        SpeechVoice(id: "af_aoede", name: "Aoede", accent: "American"),
        SpeechVoice(id: "af_jessica", name: "Jessica", accent: "American"),
        SpeechVoice(id: "af_river", name: "River", accent: "American"),
        SpeechVoice(id: "am_michael", name: "Michael", accent: "American"),
        SpeechVoice(id: "am_adam", name: "Adam", accent: "American"),
        SpeechVoice(id: "am_echo", name: "Echo", accent: "American"),
        SpeechVoice(id: "am_eric", name: "Eric", accent: "American"),
        SpeechVoice(id: "am_fenrir", name: "Fenrir", accent: "American"),
        SpeechVoice(id: "am_liam", name: "Liam", accent: "American"),
        SpeechVoice(id: "am_onyx", name: "Onyx", accent: "American"),
        SpeechVoice(id: "am_puck", name: "Puck", accent: "American"),
        SpeechVoice(id: "am_santa", name: "Santa", accent: "American"),
        SpeechVoice(id: "bf_alice", name: "Alice", accent: "British"),
        SpeechVoice(id: "bf_emma", name: "Emma", accent: "British"),
        SpeechVoice(id: "bf_isabella", name: "Isabella", accent: "British"),
        SpeechVoice(id: "bf_lily", name: "Lily", accent: "British"),
        SpeechVoice(id: "bm_daniel", name: "Daniel", accent: "British"),
        SpeechVoice(id: "bm_fable", name: "Fable", accent: "British"),
        SpeechVoice(id: "bm_george", name: "George", accent: "British"),
        SpeechVoice(id: "bm_lewis", name: "Lewis", accent: "British")
    ]

    /// The voice used until the person picks another one.
    public static let defaultVoiceID = "af_heart"

    /// The voice with the given identifier.
    public static func voice(id: String) -> SpeechVoice? {
        all.first { $0.id == id }
    }
}
