import AppKit
import SwiftUI
import XCTest
@testable import vNotesKit

/// Snapshot windows always render as the active, key window, even when the
/// test runner is in the background.
@MainActor
private final class SnapshotWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
}

/// Captures the real app window, titlebar and toolbar included, in light and
/// dark mode. The window is rendered offscreen, so no screen recording
/// permission is needed.
@MainActor
final class UISnapshotTests: XCTestCase {
    private var temporaryRoot: URL!
    private var settingsTabWasSet = false
    private var previousSettingsTab: String?
    private var previousAppearance: NSAppearance?
    private var previousAccent: AccentChoice!
    private var previousPreferences: PreferenceSnapshot!

    private let mainSize = NSSize(width: 1000, height: 628)
    private let minimumSize = NSSize(width: 900, height: 448)
    private let settingsSize = NSSize(width: 760, height: 620)
    private let settingsTabKey = "vNotes.settingsTab"

    private struct PreferenceSnapshot {
        let fontSize: Double
        let monospaced: Bool
        let markdownStyling: Bool
        let comfortableReadingWidth: Bool
        let autosaveEnabled: Bool
        let autosaveDelay: Double
        let showWordCount: Bool
        let snapshotInterval: Double
        let tagsExpanded: Bool
        let openNotePaths: [String]
        let lastOpenNotePath: String?
    }

    private struct SnapshotLibrary {
        let store: NoteStore
        let work: NoteFolder
        let empty: NoteFolder
        let primary: NoteDocument
        let secondary: NoteDocument
        let third: NoteDocument
    }

    private enum SnapshotAppearance: String, CaseIterable {
        case light
        case dark

        var name: NSAppearance.Name {
            self == .light ? .aqua : .darkAqua
        }

        var colorScheme: ColorScheme {
            self == .dark ? .dark : .light
        }
    }

    override func setUp() async throws {
        // Never touch the real library while rendering snapshots.
        temporaryRoot = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesSnapshots-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryRoot, withIntermediateDirectories: true)

        // Snapshots review the default typography and status bar, not whatever
        // the person running the tests has chosen.
        let prefs = Preferences.shared
        previousPreferences = PreferenceSnapshot(
            fontSize: prefs.fontSize,
            monospaced: prefs.useMonospacedFont,
            markdownStyling: prefs.useMarkdownStyling,
            comfortableReadingWidth: prefs.useComfortableReadingWidth,
            autosaveEnabled: prefs.autosaveEnabled,
            autosaveDelay: prefs.autosaveDelay,
            showWordCount: prefs.showWordCount,
            snapshotInterval: prefs.snapshotInterval,
            tagsExpanded: prefs.tagsExpanded,
            openNotePaths: prefs.openNotePaths,
            lastOpenNotePath: prefs.lastOpenNotePath
        )
        prefs.resetToDefaults()

        settingsTabWasSet = UserDefaults.standard.object(forKey: settingsTabKey) != nil
        previousSettingsTab = UserDefaults.standard.string(forKey: settingsTabKey)
        previousAccent = ThemeStore.shared.accent
        ThemeStore.shared.accent = .system

        let app = NSApplication.shared
        previousAppearance = app.appearance
        app.setActivationPolicy(.regular)
        app.finishLaunching()
        app.activate(ignoringOtherApps: true)
    }

    override func tearDown() async throws {
        if let previousSettingsTab, settingsTabWasSet {
            UserDefaults.standard.set(previousSettingsTab, forKey: settingsTabKey)
        } else {
            UserDefaults.standard.removeObject(forKey: settingsTabKey)
        }
        NSApp.appearance = previousAppearance
        if let previousAccent {
            ThemeStore.shared.accent = previousAccent
        }
        if let previousPreferences {
            let prefs = Preferences.shared
            prefs.fontSize = previousPreferences.fontSize
            prefs.useMonospacedFont = previousPreferences.monospaced
            prefs.useMarkdownStyling = previousPreferences.markdownStyling
            prefs.useComfortableReadingWidth = previousPreferences.comfortableReadingWidth
            prefs.autosaveEnabled = previousPreferences.autosaveEnabled
            prefs.autosaveDelay = previousPreferences.autosaveDelay
            prefs.showWordCount = previousPreferences.showWordCount
            prefs.snapshotInterval = previousPreferences.snapshotInterval
            prefs.tagsExpanded = previousPreferences.tagsExpanded
            prefs.openNotePaths = previousPreferences.openNotePaths
            prefs.lastOpenNotePath = previousPreferences.lastOpenNotePath
        }
        try? FileManager.default.removeItem(at: temporaryRoot)
    }

    // MARK: - Surfaces

    func testEditorLightAndDark() throws {
        let store = try makeLibrary().store
        try captureBoth(contentView(store, inspector: false),
                         size: mainSize,
                         named: "ui-editor")
    }

    func testTabsLightAndDark() throws {
        let library = try makeLibrary()
        let urls = [library.secondary.fileURL, library.third.fileURL].compactMap { $0 }
        library.store.open(urls: urls, focusEditor: false)
        library.store.selectDocument(library.primary, focusEditor: false)
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-tabs")
    }

    func testWideReadingWidthLightAndDark() throws {
        let store = try makeLibrary().store
        try captureBoth(contentView(store, inspector: false),
                         size: NSSize(width: 1400, height: 800),
                         named: "ui-wide-reading")
    }

    func testWideFullWidthLightAndDark() throws {
        let store = try makeLibrary().store
        Preferences.shared.useComfortableReadingWidth = false
        try captureBoth(contentView(store, inspector: false),
                         size: NSSize(width: 1400, height: 800),
                         named: "ui-wide-full-width")
    }

    func testPlumAccentLightAndDark() throws {
        ThemeStore.shared.accent = .plum
        defer { ThemeStore.shared.accent = .system }
        let store = try makeLibrary().store
        try captureBoth(contentView(store, inspector: false),
                         size: mainSize,
                         named: "ui-accent-plum")
    }

    func testGarnetAccentLightAndDark() throws {
        ThemeStore.shared.accent = .garnet
        defer { ThemeStore.shared.accent = .system }
        let store = try makeLibrary().store
        try captureBoth(contentView(store, inspector: false),
                         size: mainSize,
                         named: "ui-accent-garnet")
    }

    func testInspectorLightAndDark() throws {
        let store = try makeLibrary().store
        try captureBoth(contentView(store, inspector: true),
                         size: mainSize,
                         named: "ui-inspector")
    }

    func testInspectorPaneLightAndDark() throws {
        let library = try makeLibrary()
        let view = NoteInspectorView().environmentObject(library.store)
        try captureBoth(view,
                         size: NSSize(width: 280, height: 500),
                         named: "ui-inspector-pane",
                         styleMask: [.titled, .closable])
    }

    func testSidebarFiltersLightAndDark() throws {
        let library = try makeLibrary()
        library.store.selectedFolder = nil
        library.store.selectedTag = nil
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-sidebar-filters")
    }

    func testFolderFilterLightAndDark() throws {
        let library = try makeLibrary()
        library.store.selectedFolder = library.work.url
        library.store.selectedTag = nil
        if let url = library.secondary.fileURL {
            library.store.open(urls: [url], focusEditor: false)
        }
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-folder-filter")
    }

    func testTagFilterLightAndDark() throws {
        let library = try makeLibrary()
        Preferences.shared.tagsExpanded = true
        library.store.selectedTag = "urgent"
        library.store.selectedFolder = nil
        if let url = library.primary.fileURL {
            library.store.open(urls: [url], focusEditor: false)
        }
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-tag-filter")
    }

    func testSelectedNoteLightAndDark() throws {
        let library = try makeLibrary()
        library.store.selectedFolder = nil
        library.store.selectedTag = nil
        if let url = library.secondary.fileURL {
            library.store.open(urls: [url], focusEditor: false)
        }
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-selected-note")
    }

    func testEmptyLibraryLightAndDark() throws {
        let store = makeStore()
        try captureBoth(contentView(store, inspector: true),
                         size: mainSize,
                         named: "ui-empty-library")
    }

    func testPlumEmptyStateLightAndDark() throws {
        ThemeStore.shared.accent = .plum
        defer { ThemeStore.shared.accent = .system }
        let store = makeStore()
        try captureBoth(contentView(store, inspector: true),
                         size: mainSize,
                         named: "ui-accent-plum-empty")
    }

    func testEmptyFilterLightAndDark() throws {
        let library = try makeLibrary()
        library.store.selectedFolder = library.empty.url
        library.store.selectedTag = nil
        library.store.closeCurrentNote()
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-empty-filter")
    }

    func testSearchResultsLightAndDark() throws {
        let library = try makeLibrary()
        library.store.searchQuery = "release"
        library.store.performSearch()
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-search-results")
    }

    func testSearchNoResultsLightAndDark() throws {
        let library = try makeLibrary()
        library.store.searchQuery = "no such text anywhere"
        library.store.performSearch()
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-search-no-results")
    }

    func testPreviewLightAndDark() throws {
        let library = try makeLibrary()
        library.store.isPreviewEnabled = true
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-preview")
    }

    func testWidePreviewLightAndDark() throws {
        let library = try makeLibrary()
        library.store.isPreviewEnabled = true
        try captureBoth(contentView(library.store, inspector: false),
                         size: NSSize(width: 1400, height: 800),
                         named: "ui-wide-preview")
    }

    func testPreviewTableLightAndDark() throws {
        // NSTextTable borders and header fills draw through the text system.
        // The window-server capture keeps them; the offscreen cache fallback
        // can flatten them, so the PDF export test is the print-path check.
        let library = try makeLibrary()
        library.primary.content = """
        # Table

        | Name | Qty | Price |
        | :--- | :---: | ---: |
        | Apple | 2 | 1.50 |
        | Pear | 1 | 2.00 |
        """
        library.store.save(library.primary)
        library.store.isPreviewEnabled = true
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-preview-table")
    }

    func testTableEditorSheetLightAndDark() throws {
        let table = MarkdownTable(headers: ["Name", "Qty", "Price"],
                                  rows: [["Apple", "2", "1.50"], ["Pear", "1", "2.00"]],
                                  alignments: [.left, .center, .right])
        let request = TableEditorRequest(mode: .edit,
                                         table: table,
                                         range: NSRange(location: 0, length: 0))
        let view = TableEditorSheet(request: request,
                                    onCancel: {},
                                    onSave: { _ in })
            .themed()
        try captureBoth(view,
                         size: NSSize(width: 800, height: 540),
                         named: "ui-table-editor",
                         title: "Edit Table",
                         styleMask: [.titled, .closable])
    }

    func testLinkPreviewCardLightAndDark() throws {
        let url = URL(string: "https://example.com")!
        let preview = LinkPreview(
            url: url,
            title: "Example Domain",
            description: "This domain is for use in illustrative examples in documents. You may use it without prior coordination.",
            siteName: "Example",
            imageURL: nil
        )
        try captureBoth(LinkPreviewCard(url: url, preview: preview),
                         size: NSSize(width: 392, height: 240),
                         named: "ui-link-preview")
    }

    func testPlumPreviewLightAndDark() throws {
        ThemeStore.shared.accent = .plum
        defer { ThemeStore.shared.accent = .system }
        let library = try makeLibrary()
        library.store.isPreviewEnabled = true
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-accent-plum-preview")
    }

    func testFindBarLightAndDark() throws {
        let library = try makeLibrary()
        library.store.editor.suppressFindFocusOnAppear = true
        library.store.editor.findVisible = true
        library.store.editor.findQuery = "release"
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-find-bar")
    }

    func testPreviewFindBarLightAndDark() throws {
        let library = try makeLibrary()
        library.store.isPreviewEnabled = true
        library.store.editor.suppressFindFocusOnAppear = true
        library.store.editor.findVisible = true
        library.store.editor.findQuery = "release"
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-preview-find-bar")
    }

    func testHistoryLightAndDark() throws {
        let library = try makeLibrary()
        let document = library.primary
        let now = Date()
        let older = "An earlier draft of the weekly plan."
        let newer = "A later draft, with the release checklist attached."

        var recorded: [Snapshot] = []
        for (index, text) in [older, newer].enumerated() {
            if index > 0 { Thread.sleep(forTimeInterval: 0.02) }
            guard let snapshot = SnapshotStore.record(text: text,
                                                      for: document.id,
                                                      in: library.store.library.historyURL,
                                                      minInterval: 0) else {
                XCTFail("Could not record a history snapshot")
                return
            }
            recorded.append(snapshot)
        }
        for (index, snapshot) in recorded.enumerated() {
            let date = now.addingTimeInterval(TimeInterval(-(recorded.count - index) * 60))
            try? FileManager.default.setAttributes([.modificationDate: date],
                                                   ofItemAtPath: snapshot.url.path)
        }

        let first = library.store.snapshots(for: document).first
        let view = HistoryView(document: document, initialSelection: first)
            .environmentObject(library.store)
        try captureBoth(view,
                         size: NSSize(width: 640, height: 420),
                         named: "ui-history",
                         styleMask: [.titled, .closable])
    }

    func testSettingsGeneralLightAndDark() throws {
        try captureSettings(tab: "general", size: settingsSize)
    }

    func testSettingsAppearanceLightAndDark() throws {
        try captureSettings(tab: "appearance", size: settingsSize)
    }

    func testSettingsEditorLightAndDark() throws {
        try captureSettings(tab: "editor", size: settingsSize)
    }

    func testSettingsShortcutsLightAndDark() throws {
        try captureSettings(tab: "shortcuts", size: settingsSize)
    }

    func testSettingsAssistantLightAndDark() throws {
        let suite = "vNotesSnapshotsAssistant-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = AssistantProviderStore(defaults: defaults,
                                           secrets: SnapshotSecretStore())
        var openAI = AssistantProviderPreset.openAI.makeProvider()
        openAI.model = "gpt-4o-mini"
        try store.save(openAI, apiKey: "sk-snapshot")
        var ollama = AssistantProviderPreset.ollama.makeProvider()
        ollama.model = "llama3.2"
        try store.save(ollama, apiKey: "")

        try captureSettings(tab: "assistant",
                            size: settingsSize,
                            assistantStore: store,
                            webStore: WebAccessStore(defaults: defaults,
                                                     secrets: SnapshotSecretStore()))
    }

    func testProviderEditorLightAndDark() throws {
        let suite = "vNotesSnapshotsProviderEditor-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = AssistantProviderStore(defaults: defaults,
                                           secrets: SnapshotSecretStore())
        let view = AssistantProviderEditor(store: store, provider: nil)
            .themed()

        try captureBoth(view,
                        size: NSSize(width: 520, height: 540),
                        named: "ui-provider-editor",
                        title: "Add Provider",
                        styleMask: [.titled, .closable])
    }

    func testProviderEditorWithSavedKeyLightAndDark() throws {
        let suite = "vNotesSnapshotsProviderKey-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = AssistantProviderStore(defaults: defaults,
                                           secrets: SnapshotSecretStore())
        var provider = AssistantProviderPreset.openAI.makeProvider()
        provider.model = "gpt-4o-mini"
        try store.save(provider, apiKey: "sk-snapshot")

        let view = AssistantProviderEditor(store: store, provider: provider)
            .themed()

        try captureBoth(view,
                        size: NSSize(width: 520, height: 480),
                        named: "ui-provider-editor-saved-key",
                        title: "Edit Provider",
                        styleMask: [.titled, .closable])
    }

    func testProviderEditorConnectionSuccessLightAndDark() throws {
        let suite = "vNotesSnapshotsProviderSuccess-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = AssistantProviderStore(defaults: defaults,
                                           secrets: SnapshotSecretStore())
        let view = AssistantProviderEditor(
            store: store,
            provider: nil,
            initialStatus: .success("Connected · 11 models")
        )
        .themed()

        try captureBoth(view,
                        size: NSSize(width: 520, height: 560),
                        named: "ui-provider-editor-success",
                        title: "Add Provider",
                        styleMask: [.titled, .closable])
    }

    func testProviderEditorConnectionFailureLightAndDark() throws {
        let suite = "vNotesSnapshotsProviderFailure-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = AssistantProviderStore(defaults: defaults,
                                           secrets: SnapshotSecretStore())
        let view = AssistantProviderEditor(
            store: store,
            provider: nil,
            initialStatus: .failure("Can't reach Ollama at localhost:11434. Is it running?")
        )
        .themed()

        try captureBoth(view,
                        size: NSSize(width: 520, height: 580),
                        named: "ui-provider-editor-failure",
                        title: "Add Provider",
                        styleMask: [.titled, .closable])
    }

    func testAssistantNoteSheetLightAndDark() throws {
        let suite = "vNotesSnapshotsAssistantNote-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let providers = AssistantProviderStore(defaults: defaults,
                                               secrets: SnapshotSecretStore())
        var provider = AssistantProviderPreset.lmStudio.makeProvider()
        provider.model = "llama3.2"
        try providers.save(provider, apiKey: "")

        let view = AssistantNoteSheet(store: makeStore(),
                                      providers: providers,
                                      webStore: WebAccessStore(defaults: defaults,
                                                               secrets: SnapshotSecretStore()))
            .themed()

        try captureBoth(view,
                        size: NSSize(width: 660, height: 780),
                        named: "ui-assistant-note",
                        title: "New Note with Assistant",
                        styleMask: [.titled, .closable])
    }

    func testAssistantNoteDraftLightAndDark() throws {
        let suite = "vNotesSnapshotsAssistantDraft-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let providers = AssistantProviderStore(defaults: defaults,
                                               secrets: SnapshotSecretStore())
        var provider = AssistantProviderPreset.lmStudio.makeProvider()
        provider.model = "llama3.2"
        try providers.save(provider, apiKey: "")

        let draft = GeneratedNote(
            title: "A Short Guide to Water",
            body: """
            Water is essential to life. Small changes at home add up.

            ## Why it matters

            - Fix leaks instead of ignoring them.
            - Run the dishwasher only when it is full.
            - Water plants in the early morning.

            ## A simple habit

            Keep a bottle by the tap and refill it instead of reaching for a new one.
            """
        )
        let view = AssistantNoteSheet(store: makeStore(),
                                      providers: providers,
                                      webStore: WebAccessStore(defaults: defaults,
                                                               secrets: SnapshotSecretStore()),
                                      topic: "A short guide to water",
                                      draft: draft)
            .themed()

        try captureBoth(view,
                        size: NSSize(width: 660, height: 780),
                        named: "ui-assistant-note-draft",
                        title: "New Note with Assistant",
                        styleMask: [.titled, .closable])
    }

    func testAssistantNoteWithoutProviderLightAndDark() throws {
        let suite = "vNotesSnapshotsAssistantSetup-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let providers = AssistantProviderStore(defaults: defaults,
                                               secrets: SnapshotSecretStore())
        let view = AssistantNoteSheet(store: makeStore(),
                                      providers: providers,
                                      webStore: WebAccessStore(defaults: defaults,
                                                               secrets: SnapshotSecretStore()))
            .themed()

        try captureBoth(view,
                        size: NSSize(width: 660, height: 780),
                        named: "ui-assistant-note-setup",
                        title: "New Note with Assistant",
                        styleMask: [.titled, .closable])
    }

    func testAssistantNotePreviewLightAndDark() throws {
        // Offscreen snapshots flatten NSTextTable rows. The live sheet renders
        // the grid; MarkdownTableTests covers the table paragraph styles.
        let suite = "vNotesSnapshotsAssistantPreview-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let providers = AssistantProviderStore(defaults: defaults,
                                               secrets: SnapshotSecretStore())
        var provider = AssistantProviderPreset.lmStudio.makeProvider()
        provider.model = "llama3.2"
        try providers.save(provider, apiKey: "")

        let draft = GeneratedNote(
            title: "Water Use at Home",
            body: """
            Water adds up in small places.

            | Use | Litres |
            | --- | --- |
            | Shower | 40 |
            | Dishwasher | 12 |
            | Garden | 30 |

            ## One change

            Fix the leaking tap first.
            """
        )
        let view = AssistantNoteSheet(store: makeStore(),
                                      providers: providers,
                                      webStore: WebAccessStore(defaults: defaults,
                                                               secrets: SnapshotSecretStore()),
                                      topic: "Water use at home",
                                      draft: draft,
                                      showsPreview: true)
            .themed()

        try captureBoth(view,
                        size: NSSize(width: 660, height: 780),
                        named: "ui-assistant-note-preview",
                        title: "New Note with Assistant",
                        styleMask: [.titled, .closable])
    }

    func testAssistantPanelLightAndDark() throws {
        let suite = "vNotesSnapshotsAssistantPanel-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let providers = AssistantProviderStore(defaults: defaults,
                                               secrets: SnapshotSecretStore())
        var provider = AssistantProviderPreset.lmStudio.makeProvider()
        provider.model = "llama3.2"
        try providers.save(provider, apiKey: "")

        let library = try makeLibrary()
        library.store.assistant.setMessages([
            AssistantChatMessage(role: .user,
                                 text: "What should I do first?"),
            AssistantChatMessage(role: .assistant,
                                 text: "Start with **the weekly plan**:\n\n1. Ship the build.\n2. Write the release notes.\n3. Test the disk image.\n\n> Tag the release before pushing.")
        ], for: library.primary.id)

        let view = AssistantPanelView(store: library.store,
                                      providers: providers,
                                      webStore: WebAccessStore(defaults: defaults,
                                                               secrets: SnapshotSecretStore()))
            .frame(width: 360, height: 620)
            .themed()

        try captureBoth(view,
                        size: NSSize(width: 360, height: 640),
                        named: "ui-assistant-panel",
                        styleMask: [.titled, .closable])
    }

    func testAssistantPanelEmptyLightAndDark() throws {
        let suite = "vNotesSnapshotsAssistantPanelEmpty-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let providers = AssistantProviderStore(defaults: defaults,
                                               secrets: SnapshotSecretStore())
        var provider = AssistantProviderPreset.lmStudio.makeProvider()
        provider.model = "llama3.2"
        try providers.save(provider, apiKey: "")

        let library = try makeLibrary()
        let view = AssistantPanelView(store: library.store,
                                      providers: providers,
                                      webStore: WebAccessStore(defaults: defaults,
                                                               secrets: SnapshotSecretStore()))
            .frame(width: 360, height: 620)
            .themed()

        try captureBoth(view,
                        size: NSSize(width: 360, height: 640),
                        named: "ui-assistant-panel-empty",
                        styleMask: [.titled, .closable])
    }

    func testAssistantPanelWithoutProviderLightAndDark() throws {
        let suite = "vNotesSnapshotsAssistantPanelSetup-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let providers = AssistantProviderStore(defaults: defaults,
                                               secrets: SnapshotSecretStore())
        let library = try makeLibrary()
        let view = AssistantPanelView(store: library.store,
                                      providers: providers,
                                      webStore: WebAccessStore(defaults: defaults,
                                                               secrets: SnapshotSecretStore()))
            .frame(width: 360, height: 620)
            .themed()

        try captureBoth(view,
                        size: NSSize(width: 360, height: 640),
                        named: "ui-assistant-panel-setup",
                        styleMask: [.titled, .closable])
    }

    func testAssistantPanelWithoutNoteLightAndDark() throws {
        let suite = "vNotesSnapshotsAssistantPanelNoNote-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let providers = AssistantProviderStore(defaults: defaults,
                                               secrets: SnapshotSecretStore())
        var provider = AssistantProviderPreset.lmStudio.makeProvider()
        provider.model = "llama3.2"
        try providers.save(provider, apiKey: "")

        let store = makeStore()
        let view = AssistantPanelView(store: store,
                                      providers: providers,
                                      webStore: WebAccessStore(defaults: defaults,
                                                               secrets: SnapshotSecretStore()))
            .frame(width: 360, height: 620)
            .themed()

        try captureBoth(view,
                        size: NSSize(width: 360, height: 640),
                        named: "ui-assistant-panel-no-note",
                        styleMask: [.titled, .closable])
    }

    func testProviderMarksLightAndDark() throws {
        let providers = AssistantProviderPreset.all.map { $0.makeProvider() }

        let view = VStack(alignment: .leading, spacing: 10) {
            ForEach(providers) { provider in
                HStack(spacing: 12) {
                    ProviderMark(provider: provider)

                    Text(provider.name)

                    Spacer(minLength: 16)

                    Text(provider.logoName ?? "monogram")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(20)
        .frame(width: 360, alignment: .leading)
        .themed()

        try captureBoth(view,
                        size: NSSize(width: 360, height: 420),
                        named: "ui-provider-marks",
                        styleMask: [.titled, .closable])
    }

    func testMinimumWidthLightAndDark() throws {
        let library = try makeLibrary()
        try captureBoth(contentView(library.store, inspector: false),
                         size: minimumSize,
                         named: "ui-minimum-width")
    }

    // MARK: - Library setup

    private let sample = """
    # Weekly plan

    A short **Markdown** note with `inline code`, [the docs](https://example.com), and a list:

    - Ship the vNotes 1.0 build
    - Write the release notes
    - Test the disk image

    And a code block:

    ```swift
    let answer = 42
    print(answer)
    ```

    > Remember to tag the release before pushing.
    """

    private let checklist = """
    # Release checklist

    - Build the app
    - Sign the disk image
    - Publish the release notes
    - Tag the release in git
    """

    private let reading = """
    # Reading list

    Ideas for the next design pass:

    1. Sidebar density
    2. Toolbar grouping
    3. Keyboard flow
    """

    private func contentView(_ store: NoteStore, inspector: Bool) -> some View {
        ContentView(snapshotMode: true, inspectorVisible: inspector)
            .environmentObject(store)
            .themed()
    }

    private func makeStore() -> NoteStore {
        NoteStore(library: LibraryStore(rootURL: temporaryRoot))
    }

    @discardableResult
    private func addNote(_ store: NoteStore,
                         title: String,
                         content: String,
                         folder: URL? = nil,
                         tags: [String] = []) throws -> NoteDocument {
        store.newNote(in: folder)
        let document = try XCTUnwrap(store.currentDocument)
        store.rename(document, to: title)
        document.content = content
        store.save(document)
        for tag in tags {
            store.addTag(tag, to: document)
        }
        return document
    }

    private func makeLibrary() throws -> SnapshotLibrary {
        let store = makeStore()
        let work = try XCTUnwrap(store.createFolder(named: "Work"))
        _ = try XCTUnwrap(store.createFolder(named: "Empty"))

        // Oldest first: the sidebar sorts newest first.
        let third = try addNote(store,
                                title: "Reading list",
                                content: reading,
                                tags: ["research"])
        let secondary = try addNote(store,
                                    title: "Release checklist",
                                    content: checklist,
                                    folder: work.url,
                                    tags: ["urgent", "weekly"])
        let primary = try addNote(store,
                                  title: "Weekly plan",
                                  content: sample,
                                  tags: ["urgent", "weekly"])
        for document in store.openDocuments where document.id != primary.id {
            store.close(id: document.id)
        }
        store.selectedFolder = nil
        store.selectedTag = nil
        store.statusMessage = ""
        let actualWork = try XCTUnwrap(store.folders().first { $0.name == "Work" })
        let actualEmpty = try XCTUnwrap(store.folders().first { $0.name == "Empty" })
        return SnapshotLibrary(store: store,
                               work: actualWork,
                               empty: actualEmpty,
                               primary: primary,
                               secondary: secondary,
                               third: third)
    }

    /// Settings uses the real view. The test runner is not the active
    /// application, so AppKit can flatten the selected sidebar row in the
    /// captured image; the form content and the split layout are still
    /// reviewed, and the real Settings window is checked in the running app.
    /// Snapshots keep a titlebar for the offscreen capture; the live window
    /// hides the title and runs its content to the top edge.
    private func captureSettings(tab: String,
                                 size: NSSize,
                                 assistantStore: AssistantProviderStore? = nil,
                                 webStore: WebAccessStore? = nil) throws {
        let previous = UserDefaults.standard.string(forKey: settingsTabKey)
        UserDefaults.standard.set(tab, forKey: settingsTabKey)
        defer {
            if let previous, settingsTabWasSet {
                UserDefaults.standard.set(previous, forKey: settingsTabKey)
            } else {
                UserDefaults.standard.removeObject(forKey: settingsTabKey)
            }
        }

        let store = makeStore()
        let settings: PreferencesView
        if let assistantStore {
            settings = PreferencesView(assistantStore: assistantStore,
                                       webStore: webStore ?? .shared)
        } else {
            settings = PreferencesView()
        }
        try captureBoth(settings.environmentObject(store).themed(),
                        size: size,
                        named: "ui-settings-\(tab)",
                        title: "Settings",
                        styleMask: [.titled, .closable],
                        hidesTitle: true)
    }

    func testPreviewImageLightAndDark() throws {
        let library = try makeLibrary()
        let noteURL = try XCTUnwrap(library.primary.fileURL)
        let source = temporaryRoot.appendingPathComponent("snapshot-photo.png")
        try snapshotImageData().write(to: source)
        let asset = try AttachmentStore.storeImage(at: source, forNoteAt: noteURL)
        library.primary.content = """
        # Photo

        A picture, a missing picture, and a remote one.

        ![A blue gradient](\(asset.relativePath))

        ![Missing](.Weekly-plan.assets/gone.png)

        ![Remote](https://example.com/photo.png)

        After the pictures.
        """
        library.store.save(library.primary)
        library.store.isPreviewEnabled = true
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-preview-image")
    }

    func testEditorImageSyntaxLightAndDark() throws {
        let library = try makeLibrary()
        let noteURL = try XCTUnwrap(library.primary.fileURL)
        let source = temporaryRoot.appendingPathComponent("editor-photo.png")
        try snapshotImageData().write(to: source)
        let asset = try AttachmentStore.storeImage(at: source, forNoteAt: noteURL)
        library.primary.content = """
        # Photo

        A picture line in the source editor.

        ![A blue gradient](\(asset.relativePath))

        After the picture.
        """
        library.store.save(library.primary)
        try captureBoth(contentView(library.store, inspector: false),
                         size: mainSize,
                         named: "ui-editor-image")
    }

    // MARK: - Capture helpers

    private func snapshotImageData() throws -> Data {
        let size = NSSize(width: 320, height: 180)
        let image = NSImage(size: size)
        image.lockFocus()
        NSGradient(colors: [.systemBlue, .systemTeal])?
            .draw(in: NSRect(origin: .zero, size: size), angle: 0)
        image.unlockFocus()
        let tiff = try XCTUnwrap(image.tiffRepresentation)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: tiff))
        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }

    private func captureBoth(_ view: some View,
                             size: NSSize,
                             named name: String,
                             title: String? = nil,
                             styleMask: NSWindow.StyleMask = [.titled, .closable, .resizable, .miniaturizable],
                             hidesTitle: Bool = false) throws {
        for appearance in SnapshotAppearance.allCases {
            let image = try capture(view,
                                    size: size,
                                    appearance: appearance,
                                    title: title,
                                    styleMask: styleMask,
                                    hidesTitle: hidesTitle)
            let url = try write(image, named: "\(name)-\(appearance.rawValue)")
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        }
    }

    private func capture(_ view: some View,
                         size: NSSize,
                         appearance: SnapshotAppearance,
                         title: String? = nil,
                         styleMask: NSWindow.StyleMask,
                         hidesTitle: Bool = false) throws -> NSImage {
        let root = view
            .environment(\.colorScheme, appearance.colorScheme)
            .preferredColorScheme(appearance.colorScheme)
        let hosting = NSHostingView(rootView: root)

        let window = SnapshotWindow(contentRect: NSRect(origin: .zero, size: size),
                                    styleMask: styleMask,
                                    backing: .buffered,
                                    defer: false)
        window.isReleasedWhenClosed = false
        window.title = title ?? ""
        if hidesTitle {
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
        }
        window.contentView = hosting
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]
        window.toolbarStyle = .unified
        NSApp.appearance = NSAppearance(named: appearance.name)
        window.appearance = NSAppearance(named: appearance.name)
        hosting.appearance = NSAppearance(named: appearance.name)
        applyAppearance(NSAppearance(named: appearance.name), to: hosting)

        NSApp.activate(ignoringOtherApps: true)
        _ = NSRunningApplication.current.activate(options: [.activateAllWindows])
        window.makeKeyAndOrderFront(nil)
        window.makeKey()
        window.orderFrontRegardless()

        hosting.layoutSubtreeIfNeeded()
        applyAppearance(NSAppearance(named: appearance.name), to: hosting)
        forceLegacyScrollers(in: hosting)
        window.displayIfNeeded()
        hosting.layoutSubtreeIfNeeded()
        applyAppearance(NSAppearance(named: appearance.name), to: hosting)
        forceLegacyScrollers(in: hosting)
        window.makeFirstResponder(nil)
        window.displayIfNeeded()

        // The test runner is not the active app, so AppKit would otherwise draw
        // inactive traffic lights and gray title text. These SPI calls only
        // change the window's appearance; the window itself is still real.
        for selector in ["acquireKeyAppearance", "acquireMainAppearance"] {
            let name = NSSelectorFromString(selector)
            if window.responds(to: name) {
                window.perform(name)
            }
        }
        window.displayIfNeeded()

        defer {
            window.orderOut(nil)
            window.close()
        }

        window.display()
        Thread.sleep(forTimeInterval: 0.08)
        if let frameView = window.contentView?.superview {
            applyAppearance(NSAppearance(named: appearance.name), to: frameView)
            frameView.displayIfNeeded()
        }
        if let windowImage = screenCapture(window: window) {
            return windowImage
        }

        let frameView = window.contentView?.superview ?? hosting
        frameView.layoutSubtreeIfNeeded()
        frameView.displayIfNeeded()
        let image = NSImage(size: frameView.bounds.size)
        if let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds) {
            frameView.cacheDisplay(in: frameView.bounds, to: rep)
            image.addRepresentation(rep)
        }
        return image
    }

    /// A real window-server capture keeps system glass and materials intact.
    /// `screencapture` is a separate process, so it uses the permission the
    /// terminal already has; the test process itself only needs read access to
    /// the temporary PNG.
    private func screenCapture(window: NSWindow) -> NSImage? {
        let path = temporaryRoot
            .appendingPathComponent("capture-\(UUID().uuidString).png")
            .path
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-x", "-o", "-l\(window.windowNumber)", path]
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        do {
            try process.run()
        } catch {
            return nil
        }
        // Never spin the main run loop while waiting: SwiftUI would keep
        // flushing updates and the sample task could wait forever.
        if done.wait(timeout: .now() + 2) == .timedOut {
            process.terminate()
            return nil
        }
        guard process.terminationStatus == 0 else { return nil }
        defer { try? FileManager.default.removeItem(atPath: path) }
        return NSImage(contentsOfFile: path)
    }

    private func applyAppearance(_ appearance: NSAppearance?, to view: NSView) {
        view.appearance = appearance
        for subview in view.subviews {
            applyAppearance(appearance, to: subview)
        }
    }

    /// Legacy scrollers stay visible while the content can scroll, so the
    /// review can catch stray or clipped scroll bars.
    private func forceLegacyScrollers(in view: NSView) {
        if let scrollView = view as? NSScrollView {
            scrollView.scrollerStyle = .legacy
        }
        for subview in view.subviews {
            forceLegacyScrollers(in: subview)
        }
    }

    private func write(_ image: NSImage, named name: String) throws -> URL {
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "UISnapshot", code: 2)
        }
        let directory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("build")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("\(name).png")
        try png.write(to: url)
        return url
    }
}

/// Snapshot-only key storage. No test ever touches the real Keychain.
private final class SnapshotSecretStore: SecretStore, @unchecked Sendable {
    private var values: [String: String] = [:]

    func secret(for id: String) throws -> String? {
        values[id]
    }

    func setSecret(_ secret: String?, for id: String) throws {
        values[id] = secret
    }
}
