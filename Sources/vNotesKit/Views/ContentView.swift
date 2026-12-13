import SwiftUI
import AppKit
import os
import UniformTypeIdentifiers

public struct ContentView: View {
    private let isLiveWindow: Bool

    public init() {
        self.init(snapshotMode: false)
    }

    /// Snapshot tests render the real view but must not restore the person's
    /// window state, bootstrap the library, or register the window.
    init(snapshotMode: Bool, inspectorVisible: Bool = true) {
        isLiveWindow = !snapshotMode
        _isInspectorVisible = State(initialValue: inspectorVisible)
    }

    @EnvironmentObject private var store: NoteStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @ObservedObject private var prefs = Preferences.shared
    @ObservedObject private var speech = SpeechService.shared
    @ObservedObject private var themeStore = ThemeStore.shared
    @State private var isDropTargeted = false
    @State private var hostWindow: NSWindow?
    @State private var isInspectorVisible: Bool
    @State private var inspectorWasVisibleBeforeAssistant = true

    /// The store owns sidebar visibility so the menu item, the panel footer and
    /// the system sidebar toggle all stay in sync.
    private var splitVisibility: Binding<NavigationSplitViewVisibility> {
        Binding(
            get: { store.isOrganizePanelVisible ? .all : .detailOnly },
            set: { store.isOrganizePanelVisible = ($0 != .detailOnly) }
        )
    }

    public var body: some View {
        NavigationSplitView(columnVisibility: splitVisibility) {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 320)
        } detail: {
            VStack(spacing: 0) {
                if !store.openDocuments.isEmpty {
                    NoteTabBar()
                    Divider()
                }

                EditorAreaView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()

                Divider()
                StatusBarView()
            }
            .navigationTitle(store.selectedDocument.map { NoteTitle.shortened($0.displayTitle) } ?? "Notes")
            .navigationSubtitle(navigationSubtitle)
            .toolbar {
                // Search lives in the sidebar field, Edit > Search Notes…, and
                // Option-Command-F, so the detail toolbar holds only the three
                // actions on the open note. One group keeps them together (on
                // macOS 26 they share a single glass capsule), and the small
                // control size matches the app's other dense controls instead
                // of the default, larger toolbar symbol scale.
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        store.isPreviewEnabled.toggle()
                    } label: {
                        Label {
                            Text("Preview")
                        } icon: {
                            if store.isPreviewEnabled {
                                Image(systemName: "eye.fill")
                                    .foregroundStyle(Palette.accent)
                            } else {
                                Image(systemName: "eye")
                            }
                        }
                    }
                    .controlSize(.small)
                    .help("Toggle Markdown preview (Shift-Command-R)")

                    NoteExportMenu(document: store.selectedDocument, store: store) {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }
                    .controlSize(.small)
                    .help("Export this note as PDF, HTML, or plain text")
                    .accessibilityLabel("Export")

                    Button {
                        activateReadAloud()
                    } label: {
                        Label {
                            Text("Read Aloud")
                        } icon: {
                            Group {
                                if speech.isSpeaking {
                                    Image(systemName: readAloudSymbol)
                                        .foregroundStyle(Palette.accent)
                                } else {
                                    Image(systemName: readAloudSymbol)
                                }
                            }
                            .overlay(alignment: .topTrailing) {
                                // The download badge stays on the icon: a
                                // missing voice model still shows it and
                                // still opens Settings > Speech when tapped.
                                if isVoiceModelMissing {
                                    Image(systemName: "arrow.down.circle.fill")
                                        .resizable()
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(Palette.onAccent, Palette.accent)
                                        .frame(width: 8, height: 8)
                                        .offset(x: 4, y: -4)
                                }
                            }
                        }
                    }
                    .controlSize(.small)
                    .help(readAloudHelp)
                    .accessibilityLabel("Read Aloud")
                    .disabled(store.selectedDocument == nil)

                    Button {
                        store.isAssistantPanelVisible.toggle()
                    } label: {
                        Label {
                            Text("Assistant")
                        } icon: {
                            Image(systemName: store.isAssistantPanelVisible
                                  ? "bubble.left.and.bubble.right.fill"
                                  : "bubble.left.and.bubble.right")
                                .foregroundStyle(store.isAssistantPanelVisible
                                                 ? Palette.accent
                                                 : Color.primary)
                        }
                    }
                    .controlSize(.small)
                    .help("Show or hide the Assistant (Option-Command-A)")
                    .accessibilityLabel("Assistant")
                }
            }
        }
        // The split view, inspector, sheets, and find bar use system
        // transitions. They honor Reduce Motion automatically; no custom
        // panel animation is added here.
        .inspector(isPresented: $isInspectorVisible) {
            VStack(spacing: 0) {
                if store.isAssistantPanelVisible {
                    AssistantPanelView(store: store)
                } else {
                    NoteInspectorView()
                        .environmentObject(store)
                }
            }
            .inspectorColumnWidth(
                min: store.isAssistantPanelVisible ? 300 : 220,
                ideal: store.isAssistantPanelVisible ? 340 : 280,
                max: store.isAssistantPanelVisible ? 520 : 360
            )
            .overlay(alignment: .leading) {
                InspectorResizeHandle()
                    .frame(width: 0, height: 0)
            }
            .toolbar {
                if #available(macOS 26.0, *) {
                    ToolbarSpacer(.flexible)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        isInspectorVisible.toggle()
                    } label: {
                        Label("Inspector", systemImage: "sidebar.trailing")
                    }
                    .help("Show or hide the inspector (Control-Command-I)")
                }
            }
        }
        .onChange(of: store.searchQuery) { _, _ in
            if store.isSearching {
                store.performSearch()
            } else {
                store.searchResults = []
                store.statusMessage = ""
            }
        }
        .background(isDropTargeted ? Palette.accent.opacity(0.12) : Color.clear)
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Palette.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .padding(4)
                    .allowsHitTesting(false)
            }
        }
        .focusedSceneValue(\.noteStore, store)
        .focusedSceneValue(\.openNoteInNewWindow, { url in
            openNoteInNewWindow(url)
        })
        .focusedSceneValue(\.focusSearch, {
            focusSearchField()
        })
        .background(WindowAccessor { window in
            guard let window else { return }
            guard hostWindow !== window else { return }
            hostWindow = window
            guard isLiveWindow else { return }
            registerOpenNote()
            NoteWindowCoordinator.register(store)
        })
        .onReceive(store.objectWillChange) { _ in
            guard isLiveWindow else { return }
            DispatchQueue.main.async { persistWindowState() }
        }
        .onChange(of: store.selectedNoteURL) { _, _ in
            guard isLiveWindow else { return }
            registerOpenNote()
        }
        .onChange(of: store.openDocuments.compactMap(\.fileURL)) { _, _ in
            guard isLiveWindow else { return }
            registerOpenNote()
        }
        .onChange(of: store.editor.assistantSelectionRequest) { _, request in
            if request != nil {
                store.isAssistantPanelVisible = true
            }
        }
        .onChange(of: store.isAssistantPanelVisible) { _, visible in
            guard isLiveWindow else { return }
            if visible {
                inspectorWasVisibleBeforeAssistant = isInspectorVisible
                if !isInspectorVisible {
                    isInspectorVisible = true
                }
            } else if !inspectorWasVisibleBeforeAssistant {
                isInspectorVisible = false
            }
        }
        .onChange(of: isInspectorVisible) { _, visible in
            guard isLiveWindow else { return }
            if !visible {
                inspectorWasVisibleBeforeAssistant = false
                store.isAssistantPanelVisible = false
            }
            if prefs.inspectorVisible != visible {
                prefs.inspectorVisible = visible
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            guard isLiveWindow else { return }
            guard let window = note.object as? NSWindow, window === hostWindow else { return }
            NoteWindowCoordinator.activate(store)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { note in
            guard isLiveWindow else { return }
            guard let window = note.object as? NSWindow, window === hostWindow else { return }
            store.saveAll()
            store.assistant.cancelAll()
            OpenNotesRegistry.unregister(window: window)
        }
        .onAppear {
            if isLiveWindow { initialSetup() }
        }
        .sheet(item: $store.historyDocument) { document in
            HistoryView(document: document)
                .environmentObject(store)
        }
        .sheet(item: $store.namingRequest) { request in
            NamingSheet(request: request) { name in
                store.applyNaming(request, name: name)
                store.namingRequest = nil
            } onCancel: {
                store.namingRequest = nil
            }
        }
        .sheet(item: $store.assistantNoteRequest) { request in
            AssistantNoteSheet(store: store, draft: request.draft)
        }
        .sheet(item: $store.webNoteRequest) { _ in
            WebNoteSheet(store: store)
        }
        .alert("Error", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {
                store.errorMessage = nil
            }
        } message: {
            Text(store.errorMessage ?? "An unknown error occurred.")
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    /// The window subtitle. With a note open it names the folder the note
    /// lives in, so the title area shows the note title and where it belongs.
    private var navigationSubtitle: String {
        if store.isSearching {
            return store.searchResults.count == 1
                ? "1 result"
                : "\(store.searchResults.count) results"
        }
        if let document = store.selectedDocument {
            let folder = noteFolderName(for: document)
            if let tag = store.selectedTag {
                return "\(folder) · #\(tag)"
            }
            return folder
        }
        if let folder = store.selectedFolder {
            return folder.lastPathComponent
        }
        if let tag = store.selectedTag {
            return "#\(tag)"
        }
        return "All Notes"
    }

    private func noteFolderName(for document: NoteDocument) -> String {
        guard let url = document.fileURL else { return "Library root" }
        return NoteFolder.folder(of: url, in: store.library)?.lastPathComponent
            ?? "Library root"
    }

    /// The voice model the note is read with.
    private var speechModel: SpeechModel {
        prefs.selectedSpeechModel
    }

    private var speechLanguage: String {
        prefs.selectedSpeechLanguage
    }

    private var speechVoice: String {
        speech.effectiveVoice(for: speechModel,
                              language: speechLanguage,
                              preferred: prefs.speechVoice)
    }

    /// Whether the selected voice model still has to be downloaded before the
    /// note can be read.
    private var isVoiceModelMissing: Bool {
        !speech.isInstalled(speechModel)
    }

    /// The model is installed but has no voice to read with. This can only
    /// happen for a Phonon bundle that never finished installing.
    private var isSpeechVoiceMissing: Bool {
        !isVoiceModelMissing && speechVoice.isEmpty
    }

    /// The symbol the toolbar button shows: stop while speaking, a crossed-out
    /// speaker when the voice is missing, the speaker otherwise.
    private var readAloudSymbol: String {
        if speech.isSpeaking { return "stop.fill" }
        return isVoiceModelMissing ? "speaker.slash" : "speaker.wave.2"
    }

    private var readAloudHelp: String {
        if speech.isSpeaking { return "Stop reading" }
        if isVoiceModelMissing {
            return "Read aloud needs the \(speechModel.name) model. Click to download it in Settings."
        }
        if isSpeechVoiceMissing {
            return "Choose a voice for \(speechModel.name) in Settings."
        }
        return "Read the note aloud from the cursor"
    }

    /// Starts or stops the speech. When the voice model is missing, the button
    /// leads to the download instead of doing nothing.
    private func activateReadAloud() {
        guard !isVoiceModelMissing, !isSpeechVoiceMissing else {
            openSpeechSettings()
            return
        }
        toggleSpeech()
    }

    /// Opens Settings on the Speech tab, where the voice model is downloaded.
    private func openSpeechSettings() {
        UserDefaults.standard.set(SettingsTab.speech.rawValue, forKey: SettingsTab.storageKey)
        openSettings()
    }

    /// Reads the note aloud from the cursor, or stops the speech that is
    /// already playing.
    private func toggleSpeech() {
        if speech.isSpeaking {
            speech.stop()
            return
        }
        // In the preview the source editor is off screen. Read the rendered
        // text from the reading bar, or from the top when nothing was clicked.
        // With the editor showing, keep the caret rule: end of note reads all.
        let prose: String
        if store.editor.isPreviewActive,
           let preview = store.editor.previewSpeechText {
            prose = MarkdownSpeech.prose(fromRendered: preview.text,
                                         skipping: preview.codeBlockRanges)
        } else {
            let fromCaret = store.editor.textFromCaretToEnd()
            let source = fromCaret.isEmpty ? (store.selectedDocument?.content ?? "") : fromCaret
            prose = MarkdownSpeech.prose(from: source)
        }
        guard !prose.isEmpty else {
            AccessibilityAnnouncer.announce("There is nothing to read.")
            return
        }
        speech.speak(prose,
                     model: speechModel,
                     voice: speechVoice,
                     language: speechLanguage,
                     speed: Float(prefs.speechSpeed),
                     noteURL: store.selectedDocument?.fileURL)
    }

    private func persistWindowState() {
        if prefs.sidebarVisible != store.isOrganizePanelVisible {
            prefs.sidebarVisible = store.isOrganizePanelVisible
        }
        if prefs.inspectorVisible != isInspectorVisible {
            prefs.inspectorVisible = isInspectorVisible
        }
        if prefs.previewVisible != store.isPreviewEnabled {
            prefs.previewVisible = store.isPreviewEnabled
        }
        if prefs.findBarVisible != store.editor.findVisible {
            prefs.findBarVisible = store.editor.findVisible
        }
        let folderPath = store.selectedFolder?.path ?? ""
        if prefs.selectedFolderPath != folderPath {
            prefs.selectedFolderPath = folderPath
        }
        let tag = store.selectedTag ?? ""
        if prefs.selectedTag != tag {
            prefs.selectedTag = tag
        }
        if let url = store.selectedNoteURL, prefs.lastOpenNotePath != url.path {
            prefs.lastOpenNotePath = url.path
        }
    }

    private func initialSetup() {
        restoreWindowState()
        // Register before bootstrap so a file opened from Finder can claim
        // the first window before a blank note is created.
        NoteWindowCoordinator.register(store)
        DispatchQueue.main.async {
            // The store restores the last tab set and active tab. A window
            // created for a specific file already has that note open.
            store.bootstrap()
            restoreFindBar()
            NSApp.keyWindow?.makeFirstResponder(nil)
        }
    }

    private func restoreWindowState() {
        store.isOrganizePanelVisible = prefs.sidebarVisible
        isInspectorVisible = prefs.inspectorVisible
        store.isPreviewEnabled = prefs.previewVisible

        if let folder = restoredFolder() {
            store.selectedFolder = folder
            store.selectedTag = nil
        } else if let tag = restoredTag() {
            store.selectedTag = tag
            store.selectedFolder = nil
        } else {
            store.selectedFolder = nil
            store.selectedTag = nil
        }
    }

    private func restoredFolder() -> URL? {
        guard !prefs.selectedFolderPath.isEmpty else { return nil }
        let target = URL(fileURLWithPath: prefs.selectedFolderPath)
            .standardizedFileURL
            .resolvingSymlinksInPath()
            .path
        return store.folders().first {
            $0.url.standardizedFileURL.resolvingSymlinksInPath().path == target
        }?.url
    }

    private func restoredTag() -> String? {
        guard !prefs.selectedTag.isEmpty else { return nil }
        return store.tagCounts().first { $0.tag == prefs.selectedTag }?.tag
    }

    private func restoreFindBar() {
        guard prefs.findBarVisible, store.selectedDocument != nil else {
            if store.selectedDocument == nil { prefs.findBarVisible = false }
            return
        }
        // Restore the bar without stealing focus at launch.
        store.editor.suppressFindFocusOnAppear = true
        store.editor.findVisible = true
    }

    /// Focuses the library search field. The field lives in the sidebar, so a
    /// collapsed sidebar opens first and the focus lands after it slides in.
    private func focusSearchField() {
        guard store.isOrganizePanelVisible else {
            store.isOrganizePanelVisible = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                applySearchFocus()
            }
            return
        }
        applySearchFocus()
    }

    private func applySearchFocus() {
        // The field is an AppKit search field inside the sidebar, so it is
        // found in the window's view hierarchy and made first responder.
        guard let window = hostWindow ?? NSApp.keyWindow else { return }
        if focusSearch(in: window.contentView) { return }
        for item in window.toolbar?.items ?? [] {
            if focusSearch(in: item.view) { return }
        }
    }

    private func focusSearch(in view: NSView?) -> Bool {
        guard let view else { return false }
        if let field = view as? NSSearchField,
           field.identifier?.rawValue == SidebarSearchField.accessibilityIdentifier {
            view.window?.makeFirstResponder(field)
            field.selectText(nil)
            return true
        }
        for subview in view.subviews {
            if focusSearch(in: subview) { return true }
        }
        return false
    }

    private func registerOpenNote() {
        guard let hostWindow else { return }
        let urls = store.openDocuments.compactMap(\.fileURL)
        if urls.isEmpty {
            OpenNotesRegistry.unregister(window: hostWindow)
        } else {
            OpenNotesRegistry.register(urls: urls, window: hostWindow, store: store)
        }
    }

    private func openNoteInNewWindow(_ url: URL) {
        if OpenNotesRegistry.focus(url: url) {
            return
        }
        openWindow(value: url)
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        let collected = OSAllocatedUnfairLock(initialState: [URL]())
        let group = DispatchGroup()
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url {
                    collected.withLock { $0.append(url) }
                }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            store.open(urls: collected.withLock { $0 })
        }
        return true
    }
}
