import Foundation
import Combine

/// The widest comfortable line for prose, in points.
public enum ReadingWidth {
    public static let comfortablePointWidth: CGFloat = 700
}

/// User preferences, persisted in `UserDefaults`.
@MainActor
public final class Preferences: ObservableObject {
    public static let shared = Preferences()

    private let defaults: UserDefaults

    private enum Key {
        static let fontSize = "vnotes.fontSize"
        static let monospaced = "vnotes.monospaced"
        static let markdownStyling = "vnotes.markdownStyling"
        static let comfortableReadingWidth = "vnotes.comfortableReadingWidth"
        static let autosaveEnabled = "vnotes.autosaveEnabled"
        static let autosaveDelay = "vnotes.autosaveDelay"
        static let showWordCount = "vnotes.showWordCount"
        static let snapshotInterval = "vnotes.snapshotInterval"
        static let lastOpenNotePath = "vnotes.lastOpenNotePath"
        static let openNotePaths = "vnotes.openNotePaths"
        static let scrollPositions = "vnotes.scrollPositions"
        static let sidebarVisible = "vnotes.window.sidebarVisible"
        static let inspectorVisible = "vnotes.window.inspectorVisible"
        static let previewVisible = "vnotes.window.previewVisible"
        static let findBarVisible = "vnotes.window.findBarVisible"
        static let selectedFolderPath = "vnotes.window.selectedFolder"
        static let selectedTag = "vnotes.window.selectedTag"
        static let tagsExpanded = "vnotes.window.tagsExpanded"
        static let speechModel = "vnotes.speech.model"
        static let speechVoice = "vnotes.speech.voice"
        static let speechLanguage = "vnotes.speech.language"
        static let speechVoices = "vnotes.speech.voices"
        static let speechLanguages = "vnotes.speech.languages"
        static let speechSpeed = "vnotes.speech.speed"
    }

    @Published public var fontSize: Double { didSet { defaults.set(fontSize, forKey: Key.fontSize) } }
    @Published public var useMonospacedFont: Bool { didSet { defaults.set(useMonospacedFont, forKey: Key.monospaced) } }
    @Published public var useMarkdownStyling: Bool {
        didSet { defaults.set(useMarkdownStyling, forKey: Key.markdownStyling) }
    }
    @Published public var useComfortableReadingWidth: Bool {
        didSet { defaults.set(useComfortableReadingWidth, forKey: Key.comfortableReadingWidth) }
    }
    @Published public var autosaveEnabled: Bool { didSet { defaults.set(autosaveEnabled, forKey: Key.autosaveEnabled) } }
    @Published public var autosaveDelay: Double { didSet { defaults.set(autosaveDelay, forKey: Key.autosaveDelay) } }
    @Published public var showWordCount: Bool { didSet { defaults.set(showWordCount, forKey: Key.showWordCount) } }
    @Published public var snapshotInterval: Double { didSet { defaults.set(snapshotInterval, forKey: Key.snapshotInterval) } }

    /// Whether the sidebar's Tags section is open. It starts collapsed and
    /// remembers the last choice across launches.
    @Published public var tagsExpanded: Bool {
        didSet { defaults.set(tagsExpanded, forKey: Key.tagsExpanded) }
    }

    /// The voice each model was last read with. Keeping one per model means
    /// switching from Kokoro to Phonon and back does not forget the choice.
    private var voicesByModel: [String: String] = [:]
    private var languagesByModel: [String: String] = [:]

    /// The voice model the note is read with.
    @Published public var speechModelID: String {
        didSet {
            guard oldValue != speechModelID else { return }
            voicesByModel[oldValue] = speechVoice
            languagesByModel[oldValue] = speechLanguage
            defaults.set(voicesByModel, forKey: Key.speechVoices)
            defaults.set(languagesByModel, forKey: Key.speechLanguages)
            defaults.set(speechModelID, forKey: Key.speechModel)

            let model = selectedSpeechModel
            speechVoice = voicesByModel[speechModelID]
                ?? SpeechModelCatalog.defaultVoiceID(for: model)
                ?? ""
            speechLanguage = languagesByModel[speechModelID] ?? model.defaultLanguage
        }
    }

    /// The voice the active model reads with.
    @Published public var speechVoice: String {
        didSet {
            defaults.set(speechVoice, forKey: Key.speechVoice)
            voicesByModel[speechModelID] = speechVoice
            defaults.set(voicesByModel, forKey: Key.speechVoices)
        }
    }

    /// The language the active model normalizes text for.
    @Published public var speechLanguage: String {
        didSet {
            defaults.set(speechLanguage, forKey: Key.speechLanguage)
            languagesByModel[speechModelID] = speechLanguage
            defaults.set(languagesByModel, forKey: Key.speechLanguages)
        }
    }

    /// How fast the note is read, from 0.5 to 2.0. Kokoro only.
    @Published public var speechSpeed: Double {
        didSet { defaults.set(speechSpeed, forKey: Key.speechSpeed) }
    }

    /// The active voice model.
    public var selectedSpeechModel: SpeechModel {
        SpeechModelCatalog.model(id: speechModelID) ?? SpeechModelCatalog.kokoro
    }

    /// The active language, falling back to the model's first language when a
    /// previously chosen language is not one the model speaks.
    public var selectedSpeechLanguage: String {
        let model = selectedSpeechModel
        if model.languages.contains(where: { $0.id == speechLanguage }) {
            return speechLanguage
        }
        return model.defaultLanguage
    }

    private convenience init() {
        self.init(defaults: .standard)
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        fontSize = defaults.object(forKey: Key.fontSize) as? Double ?? 13
        useMonospacedFont = defaults.bool(forKey: Key.monospaced)
        useMarkdownStyling = defaults.object(forKey: Key.markdownStyling) as? Bool ?? true
        useComfortableReadingWidth = defaults.object(forKey: Key.comfortableReadingWidth) as? Bool ?? true
        autosaveEnabled = defaults.object(forKey: Key.autosaveEnabled) as? Bool ?? true
        autosaveDelay = defaults.object(forKey: Key.autosaveDelay) as? Double ?? 1.5
        showWordCount = defaults.object(forKey: Key.showWordCount) as? Bool ?? true
        snapshotInterval = defaults.object(forKey: Key.snapshotInterval) as? Double ?? 60
        tagsExpanded = defaults.object(forKey: Key.tagsExpanded) as? Bool ?? false

        let legacyVoice = defaults.string(forKey: Key.speechVoice)
            ?? SpeechVoiceCatalog.defaultVoiceID
        voicesByModel = defaults.dictionary(forKey: Key.speechVoices) as? [String: String] ?? [:]
        languagesByModel = defaults.dictionary(forKey: Key.speechLanguages) as? [String: String] ?? [:]

        let storedModelID = defaults.string(forKey: Key.speechModel)
            ?? SpeechModelCatalog.defaultModelID
        let modelID = SpeechModelCatalog.model(id: storedModelID)?.id
            ?? SpeechModelCatalog.defaultModelID
        speechModelID = modelID

        let model = SpeechModelCatalog.model(id: modelID) ?? SpeechModelCatalog.kokoro
        voicesByModel[modelID] = voicesByModel[modelID] ?? legacyVoice
        speechVoice = voicesByModel[modelID] ?? legacyVoice

        let storedLanguage = defaults.string(forKey: Key.speechLanguage) ?? ""
        let language = model.languages.contains(where: { $0.id == storedLanguage })
            ? storedLanguage
            : (languagesByModel[modelID] ?? model.defaultLanguage)
        speechLanguage = language
        languagesByModel[modelID] = language

        speechSpeed = defaults.object(forKey: Key.speechSpeed) as? Double ?? 1.0
    }

    /// Window chrome and library filter from the last session. These are
    /// written by the focused window and applied to a fresh window.
    public var sidebarVisible: Bool {
        get { defaults.object(forKey: Key.sidebarVisible) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.sidebarVisible) }
    }

    public var inspectorVisible: Bool {
        get { defaults.object(forKey: Key.inspectorVisible) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.inspectorVisible) }
    }

    public var previewVisible: Bool {
        get { defaults.bool(forKey: Key.previewVisible) }
        set { defaults.set(newValue, forKey: Key.previewVisible) }
    }

    public var findBarVisible: Bool {
        get { defaults.bool(forKey: Key.findBarVisible) }
        set { defaults.set(newValue, forKey: Key.findBarVisible) }
    }

    public var selectedFolderPath: String {
        get { defaults.string(forKey: Key.selectedFolderPath) ?? "" }
        set { defaults.set(newValue, forKey: Key.selectedFolderPath) }
    }

    public var selectedTag: String {
        get { defaults.string(forKey: Key.selectedTag) ?? "" }
        set { defaults.set(newValue, forKey: Key.selectedTag) }
    }

    /// The note the last window was showing. Used only when a fresh window
    /// has no scene state of its own.
    public var lastOpenNotePath: String? {
        get { defaults.string(forKey: Key.lastOpenNotePath) }
        set {
            if let newValue {
                defaults.set(newValue, forKey: Key.lastOpenNotePath)
            } else {
                defaults.removeObject(forKey: Key.lastOpenNotePath)
            }
        }
    }

    /// The notes open as tabs in the last window, in tab order. A fresh
    /// window restores this set so tabs survive a relaunch.
    public var openNotePaths: [String] {
        get { defaults.stringArray(forKey: Key.openNotePaths) ?? [] }
        set { defaults.set(newValue, forKey: Key.openNotePaths) }
    }

    /// Editor scroll offset, keyed by the note file so switching notes or
    /// relaunching returns to the same place.
    public func scrollPosition(for url: URL?) -> Double {
        guard let key = Self.scrollKey(for: url) else { return 0 }
        return scrollPositions[key] ?? 0
    }

    public func setScrollPosition(_ y: Double, for url: URL?) {
        guard let key = Self.scrollKey(for: url) else { return }
        var positions = scrollPositions
        if y <= 0 {
            positions[key] = nil
        } else {
            positions[key] = y
        }
        scrollPositions = positions
    }

    public func moveScrollPosition(from oldURL: URL?, to newURL: URL?) {
        guard let oldKey = Self.scrollKey(for: oldURL),
              let newKey = Self.scrollKey(for: newURL),
              oldKey != newKey else { return }
        var positions = scrollPositions
        guard let value = positions.removeValue(forKey: oldKey) else { return }
        positions[newKey] = value
        scrollPositions = positions
    }

    private var scrollPositions: [String: Double] {
        get {
            let raw = defaults.dictionary(forKey: Key.scrollPositions) ?? [:]
            return raw.compactMapValues { value in
                if let number = value as? NSNumber { return number.doubleValue }
                return value as? Double
            }
        }
        set { defaults.set(newValue, forKey: Key.scrollPositions) }
    }

    private static func scrollKey(for url: URL?) -> String? {
        url?.standardizedFileURL.resolvingSymlinksInPath().path
    }

    public func resetToDefaults() {
        fontSize = 13
        useMonospacedFont = false
        useMarkdownStyling = true
        useComfortableReadingWidth = true
        autosaveEnabled = true
        autosaveDelay = 1.5
        showWordCount = true
        snapshotInterval = 60
        tagsExpanded = false
    }
}
