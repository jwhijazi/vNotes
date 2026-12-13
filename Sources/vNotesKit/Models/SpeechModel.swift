import Foundation

/// Which runtime reads a model.
public enum SpeechEngineKind: String, Sendable {
    /// Kokoro-82M through `KokoroCoreML`.
    case kokoro
    /// Phonon 40M through the `PhononTTS` Swift package.
    case phonon
}

/// One language a voice model can read.
public struct SpeechLanguage: Identifiable, Hashable, Sendable {
    /// The language code Phonon uses for text normalization, such as `en` or `fr`.
    public let id: String
    /// The name shown in Settings.
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    public static let english = SpeechLanguage(id: "en", name: "English")
    public static let french = SpeechLanguage(id: "fr", name: "French")
    public static let german = SpeechLanguage(id: "de", name: "German")
    public static let spanish = SpeechLanguage(id: "es", name: "Spanish")
    public static let portuguese = SpeechLanguage(id: "pt", name: "Portuguese")
    public static let arabic = SpeechLanguage(id: "ar", name: "Arabic")

    /// The English display name for a language code.
    public static func displayName(for code: String) -> String {
        switch code.lowercased() {
        case "en": return "English"
        case "fr": return "French"
        case "de": return "German"
        case "es": return "Spanish"
        case "pt": return "Portuguese"
        case "ar": return "Arabic"
        default: return code.uppercased()
        }
    }
}

/// One voice model the person can download and read notes with.
public struct SpeechModel: Identifiable, Hashable, Sendable {
    public let id: String
    public let engine: SpeechEngineKind
    /// The name shown in Settings.
    public let name: String
    /// The languages and voice count, shown under the name.
    public let summary: String
    public let languages: [SpeechLanguage]
    /// The zip to download, or nil when the engine downloads its own model.
    public let downloadURL: URL?
    /// The SHA-256 of the zip in `downloadURL`.
    public let downloadSHA256: String?
    /// The approximate download size, in bytes.
    public let downloadSize: Int64
    public let license: String
    public let licenseURL: URL?

    public init(id: String,
                engine: SpeechEngineKind,
                name: String,
                summary: String,
                languages: [SpeechLanguage],
                downloadURL: URL?,
                downloadSHA256: String?,
                downloadSize: Int64,
                license: String,
                licenseURL: URL?) {
        self.id = id
        self.engine = engine
        self.name = name
        self.summary = summary
        self.languages = languages
        self.downloadURL = downloadURL
        self.downloadSHA256 = downloadSHA256
        self.downloadSize = downloadSize
        self.license = license
        self.licenseURL = licenseURL
    }

    /// The language used until the person picks another one.
    public var defaultLanguage: String {
        languages.first?.id ?? "en"
    }

    /// Kokoro has a speed control; Phonon bakes its pace into the model.
    public var supportsSpeed: Bool {
        engine == .kokoro
    }

    public var isPhonon: Bool {
        engine == .phonon
    }

    /// Where the installed model lives. Phonon models sit with the rest of the
    /// app's data, so removing one never touches the Kokoro download.
    public var directory: URL {
        switch engine {
        case .kokoro:
            return KokoroBridge.defaultModelDirectory
        case .phonon:
            return URL.applicationSupportDirectory
                .appendingPathComponent("vNotes", isDirectory: true)
                .appendingPathComponent("Models", isDirectory: true)
                .appendingPathComponent("Phonon", isDirectory: true)
                .appendingPathComponent(id, isDirectory: true)
        }
    }
}

/// Every voice model vNotes offers.
public enum SpeechModelCatalog {
    public static let kokoro = SpeechModel(
        id: "kokoro",
        engine: .kokoro,
        name: "Kokoro 82M",
        summary: "English · 28 voices",
        languages: [.english],
        downloadURL: nil,
        downloadSHA256: nil,
        downloadSize: 99_000_000,
        license: "Apache 2.0",
        licenseURL: URL(string: "https://www.apache.org/licenses/LICENSE-2.0")
    )

    public static let phononMultilingual = SpeechModel(
        id: "phonon-multilingual",
        engine: .phonon,
        name: "Phonon Multilingual",
        summary: "English, French, German, Spanish, Portuguese · 20 voices",
        languages: [.english, .french, .german, .spanish, .portuguese],
        downloadURL: URL(string: "https://github.com/jwhijazi/vNotes/releases/download/phonon-models-v1/phonon-40m-multilingual-coreml.zip"),
        downloadSHA256: "0c927111ed7cbdc3d4f2cfaf8ff3af10edacf8ac470be74c122b01afea6b5c5d",
        downloadSize: 93_657_618,
        license: "CC BY-NC 4.0",
        licenseURL: URL(string: "https://creativecommons.org/licenses/by-nc/4.0/")
    )

    public static let phononArabic = SpeechModel(
        id: "phonon-arabic",
        engine: .phonon,
        name: "Phonon Arabic",
        summary: "Arabic · 6 voices",
        languages: [.arabic],
        downloadURL: URL(string: "https://github.com/jwhijazi/vNotes/releases/download/phonon-models-v1/phonon-40m-ar-coreml.zip"),
        downloadSHA256: "14d3b10d7ed8f42918dd8ede567780a51d1fb94ff4155549f1d5a7a5fb05cc0c",
        downloadSize: 90_187_456,
        license: "CC BY-NC 4.0",
        licenseURL: URL(string: "https://creativecommons.org/licenses/by-nc/4.0/")
    )

    /// Every model, in the order Settings lists them.
    public static let all: [SpeechModel] = [kokoro, phononMultilingual, phononArabic]

    /// The model used until the person picks another one.
    public static let defaultModelID = kokoro.id

    public static func model(id: String) -> SpeechModel? {
        all.first { $0.id == id }
    }

    /// The voice a model starts with, when its voices are fixed in the app.
    public static func defaultVoiceID(for model: SpeechModel) -> String? {
        model.engine == .kokoro ? SpeechVoiceCatalog.defaultVoiceID : nil
    }
}

/// A model download that could not be completed.
public enum SpeechModelError: LocalizedError {
    /// The model has no zip URL or checksum.
    case missingDownload
    /// The server answered with a status other than 200.
    case badResponse(Int)
    /// The downloaded zip did not match the catalog's SHA-256.
    case checksumMismatch
    /// The zip could not be unpacked.
    case unpackFailed

    public var errorDescription: String? {
        switch self {
        case .missingDownload:
            return "This model has no download address."
        case .badResponse(let status):
            return "The model server answered with HTTP \(status)."
        case .checksumMismatch:
            return "The downloaded model did not match its checksum."
        case .unpackFailed:
            return "The downloaded model could not be unpacked."
        }
    }
}
