import AppKit
import Combine
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The app's central store: open notes, autosave, snapshots, global search.
@MainActor
public final class NoteStore: ObservableObject {
    public let library: LibraryStore
    public let editor = EditorController()
    /// The Assistant panel's in-memory conversations, one per open note.
    let assistant = AssistantChatStore()
    /// Undo manager for library-level actions (rename, move, …).
    public let undoManager = UndoManager()

    /// Notes open as tabs in this window, in tab order.
    @Published public private(set) var openDocuments: [NoteDocument] = []
    /// The active tab. `selectedDocument` is the view-facing name.
    @Published public private(set) var currentDocument: NoteDocument? {
        didSet {
            if let oldValue, oldValue.id != currentDocument?.id {
                assistant.stop(oldValue.id, status: "Stopped when you switched notes.")
            }
            observeCurrentDocument()
        }
    }
    @Published public var searchQuery = ""
    @Published public var searchResults: [SearchResult] = []
    @Published public var isPreviewEnabled = false
    /// Whether the right column is showing the Assistant instead of the Inspector.
    @Published public var isAssistantPanelVisible = false
    @Published public var statusMessage = "" {
        didSet {
            guard statusMessage != oldValue else { return }
            scheduleStatusClear()
        }
    }
    @Published public var errorMessage: String?
    @Published public var historyDocument: NoteDocument?
    /// One naming prompt per window, presented by `ContentView`.
    @Published public var namingRequest: NamingRequest?
    /// The generated-note sheet, presented by `ContentView`. A prefilled draft
    /// starts the Create Note from Answer flow.
    @Published var assistantNoteRequest: AssistantNoteRequest?
    /// The URL import sheet, presented by `ContentView`.
    @Published var webNoteRequest: WebNoteRequest?
    @Published public var isOrganizePanelVisible = true
    @Published public private(set) var recentNoteURLs: [URL] = []

    /// Which folder is highlighted in the sidebar (nil = all notes).
    @Published public var selectedFolder: URL?
    /// Which tag is highlighted in the sidebar (nil = all notes).
    @Published public var selectedTag: String?

    private var autosaveTasks: [UUID: DispatchWorkItem] = [:]
    private var statusClearTask: Task<Void, Never>?
    private var currentDocumentCancellable: AnyCancellable?
    private var cancellables = Set<AnyCancellable>()
    private var isApplyingRemoteLibraryChange = false
    private let prefs = Preferences.shared
    /// Moves an unused picture to the Trash. Tests replace this so they never
    /// touch the real Trash.
    var trashImage: (URL) throws -> Void = { url in
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }
    /// Moves a deleted note to the Trash. Tests replace this so they never
    /// touch the real Trash.
    var trashNote: (URL) throws -> Void = { url in
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }
    /// Downloads a remote picture. Tests replace this to stay offline.
    var fetchRemoteImage: (URL) async throws -> (Data, String?) = { url in
        try await NoteStore.fetchRemoteImage(url)
    }

    /// Broadcast when one window changes the library on disk, so every other
    /// window refreshes its sidebar.
    public static let libraryDidChange = Notification.Name("vNotes.libraryDidChange")
    private static let recentNotesKey = "vNotes.recentNotes"

    public init(library: LibraryStore = LibraryStore(), initialURL: URL? = nil) {
        self.library = library
        library.prepare()

        if let stored = UserDefaults.standard.array(forKey: Self.recentNotesKey) as? [String] {
            recentNoteURLs = stored
                .map { URL(fileURLWithPath: $0) }
                .filter { FileManager.default.fileExists(atPath: $0.path) }
        }

        // The editor is a nested observable: forward its changes so views that
        // watch the store (toolbar, find bar visibility) also update.
        editor.objectWillChange
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: Self.libraryDidChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] note in
                guard let self else { return }
                guard (note.object as? NoteStore) !== self else { return }
                self.isApplyingRemoteLibraryChange = true
                self.libraryRevision += 1
                self.isApplyingRemoteLibraryChange = false
            }
            .store(in: &cancellables)

        // A quit is the last safe moment to remove pictures the note no
        // longer uses: the undo stack is going away with the process.
        NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
            .sink { [weak self] _ in
                guard let self else { return }
                for document in self.openDocuments {
                    self.sweepUnusedImages(for: document)
                }
            }
            .store(in: &cancellables)

        if let initialURL {
            open(urls: [initialURL], focusEditor: false)
        }
    }

    // MARK: - Lifecycle

    private func observeCurrentDocument() {
        currentDocumentCancellable = currentDocument?.objectWillChange
            .sink { [weak self] in self?.objectWillChange.send() }
    }

    private func scheduleStatusClear() {
        statusClearTask?.cancel()
        let message = statusMessage
        guard !message.isEmpty else { return }
        statusClearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled, let self, self.statusMessage == message else { return }
            self.statusMessage = ""
        }
    }

    public func bootstrap(preferredURL: URL? = nil) {
        guard currentDocument == nil, openDocuments.isEmpty else { return }

        if let preferredURL {
            if isRestorableNote(preferredURL) {
                open(urls: [preferredURL], focusEditor: false)
            } else {
                openNewestNote(focusEditor: false)
            }
            return
        }

        let restored = prefs.openNotePaths
            .map { URL(fileURLWithPath: $0) }
            .filter { isRestorableNote($0) }
        if !restored.isEmpty {
            open(urls: restored, focusEditor: false)
            if let path = prefs.lastOpenNotePath,
               let selected = document(for: URL(fileURLWithPath: path)) {
                selectDocument(selected, focusEditor: false)
            }
            return
        }

        // Upgrade path: older builds saved only the active note.
        if let path = prefs.lastOpenNotePath {
            let last = URL(fileURLWithPath: path)
            if isRestorableNote(last) {
                open(urls: [last], focusEditor: false)
                return
            }
        }

        openNewestNote(focusEditor: false)
    }

    private func openNewestNote(focusEditor: Bool) {
        let files = library.noteFiles()
        if files.isEmpty {
            createNote(in: nil, focusEditor: focusEditor)
        } else {
            // The newest note opens in the first tab; the rest stay in the sidebar.
            open(urls: [files[0]], focusEditor: focusEditor)
        }
    }

    private func isRestorableNote(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else { return false }
        return true
    }

    // MARK: - Documents

    /// The note in the editor. `selectedDocument` is kept as the view-facing
    /// name so the editor, commands and status bar read the same value.
    public var selectedDocument: NoteDocument? { currentDocument }

    /// The file backing the current note, when it has one.
    public var selectedNoteURL: URL? {
        currentDocument?.fileURL?.standardizedFileURL
    }

    public func newNote() {
        createNote(in: nil, focusEditor: true)
    }

    /// Creates a new note and files it straight into a folder.
    public func newNote(in folder: URL?) {
        createNote(in: folder, focusEditor: true)
    }

    /// Opens the generated-note sheet. Like New Note, it does not need an
    /// existing note.
    public func beginAssistantNote() {
        assistantNoteRequest = AssistantNoteRequest(draft: nil)
    }

    /// Opens the New Note from Web Page sheet.
    public func beginWebNote() {
        webNoteRequest = WebNoteRequest()
    }

    /// Creates a note from a web page. Pictures are stored beside the note
    /// before the file is written, so every link in the note is local from the
    /// first save. The source line at the bottom keeps the origin.
    @discardableResult
    func createWebNote(title: String,
                              sourceTitle: String,
                              markdown: String,
                              source: URL,
                              images: [WebNoteImage],
                              in folder: URL?) -> NoteDocument? {
        var cleanTitle = cleanedNoteName(title)
        while cleanTitle.hasPrefix("#") {
            cleanTitle.removeFirst()
        }
        cleanTitle = cleanTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        var body = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, !body.isEmpty else { return nil }

        saveCurrentIfNeeded()

        let noteURL = library.allocateURL(named: cleanTitle, in: folder)
        for image in images {
            guard let asset = try? AttachmentStore.storeImage(
                data: image.data,
                fileExtension: image.fileExtension,
                preferredName: image.preferredName,
                forNoteAt: noteURL
            ) else { continue }
            body = body.replacingOccurrences(
                of: "](\(image.remoteURL.absoluteString))",
                with: "](\(asset.relativePath))"
            )
        }

        let linkTitle = sourceTitle
            .replacingOccurrences(of: "[", with: "")
            .replacingOccurrences(of: "]", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let sourceLine = "Source: [\(linkTitle.isEmpty ? cleanTitle : linkTitle)](\(source.absoluteString))"
        let content = "# \(cleanTitle)\n\n\(body)\n\n\(sourceLine)\n"

        let document = NoteDocument(content: content)
        document.fileURL = noteURL
        openDocuments.append(document)
        currentDocument = document
        save(document)
        recordRecent(noteURL)
        libraryRevision += 1
        persistOpenTabs()
        editor.requestFocus(for: document.id, content: document.content)
        statusMessage = "Created “\(cleanTitle)”"
        return document
    }

    /// Creates a note from a generated draft. The title becomes both the file
    /// name and the first line, using the app's title convention.
    @discardableResult
    public func createNote(title: String, markdown: String, in folder: URL?) -> NoteDocument? {
        var cleanTitle = cleanedNoteName(title)
        while cleanTitle.hasPrefix("#") {
            cleanTitle.removeFirst()
        }
        cleanTitle = cleanTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, !body.isEmpty else { return nil }

        saveCurrentIfNeeded()

        let content = "# \(cleanTitle)\n\n\(body)\n"
        let document = NoteDocument(content: content)
        document.fileURL = library.allocateURL(named: cleanTitle, in: folder)
        openDocuments.append(document)
        currentDocument = document
        save(document)
        if let url = document.fileURL {
            recordRecent(url)
        }
        libraryRevision += 1
        persistOpenTabs()
        editor.requestFocus(for: document.id, content: document.content)
        statusMessage = "Created “\(cleanTitle)”"
        return document
    }

    /// New notes are written immediately so they appear in the sidebar and
    /// survive a quit even when the person never types anything.
    private func createNote(in folder: URL?, focusEditor: Bool) {
        saveCurrentIfNeeded()
        let document = NoteDocument(content: "")
        document.fileURL = library.allocateURL(in: folder)
        openDocuments.append(document)
        currentDocument = document
        save(document)
        if let url = document.fileURL {
            recordRecent(url)
        }
        libraryRevision += 1
        persistOpenTabs()
        if focusEditor {
            editor.requestFocus(for: document.id, content: document.content)
        }
    }

    public func clearRecentNotes() {
        recentNoteURLs = []
        UserDefaults.standard.removeObject(forKey: Self.recentNotesKey)
    }

    private func recordRecent(_ url: URL) {
        let standardized = url.standardizedFileURL
        recentNoteURLs.removeAll { $0.standardizedFileURL == standardized }
        recentNoteURLs.insert(standardized, at: 0)
        if recentNoteURLs.count > 10 {
            recentNoteURLs.removeLast(recentNoteURLs.count - 10)
        }
        UserDefaults.standard.set(recentNoteURLs.map(\.path), forKey: Self.recentNotesKey)
    }

    /// Removes a tag from every note that uses it.
    public func removeTagEverywhere(_ tag: String) {
        for note in library.noteFiles() {
            var metadata = MetadataStore.read(for: note)
            guard metadata.tags.contains(tag) else { continue }
            metadata.tags.removeAll { $0 == tag }
            MetadataStore.write(metadata, for: note)
        }
        for document in openDocuments where document.tags.contains(tag) {
            document.tags.removeAll { $0 == tag }
            writeMetadata(for: document)
        }
        if selectedTag == tag { selectedTag = nil }
        libraryRevision += 1
        statusMessage = "Removed tag “\(tag)”"
    }

    /// Opens each file as a tab and activates the last one. A file that is
    /// already open is selected instead of read from disk again, so unsaved
    /// text in that tab survives.
    public func open(urls: [URL], focusEditor: Bool = true) {
        guard !urls.isEmpty else { return }

        var target: NoteDocument?
        for url in urls {
            let standardized = url.standardizedFileURL
            if let existing = document(for: standardized) {
                recordRecent(standardized)
                target = existing
                continue
            }

            let document = NoteDocument(content: library.readText(at: standardized),
                                        fileURL: standardized)
            document.tags = MetadataStore.read(for: standardized).tags
            openDocuments.append(document)
            recordRecent(standardized)
            target = document
        }

        guard let target else { return }
        if currentDocument !== target {
            saveCurrentIfNeeded()
            currentDocument = target
        }
        persistOpenTabs()
        if focusEditor {
            editor.requestFocus(for: target.id, content: target.content)
        }
    }

    /// Makes an open note the active tab.
    public func selectDocument(_ document: NoteDocument, focusEditor: Bool = true) {
        guard openDocuments.contains(where: { $0 === document }) else { return }

        if currentDocument !== document {
            saveCurrentIfNeeded()
            currentDocument = document
        }
        if let url = document.fileURL {
            recordRecent(url)
        }
        persistOpenTabs()
        if focusEditor {
            editor.requestFocus(for: document.id, content: document.content)
        }
    }

    @discardableResult
    public func selectDocument(for url: URL, focusEditor: Bool = true) -> Bool {
        guard let document = document(for: url) else { return false }
        selectDocument(document, focusEditor: focusEditor)
        return true
    }

    public func selectDocument(id: UUID, focusEditor: Bool = true) {
        guard let document = openDocuments.first(where: { $0.id == id }) else { return }
        selectDocument(document, focusEditor: focusEditor)
    }

    public func selectNextTab() {
        guard openDocuments.count > 1,
              let current = currentDocument,
              let index = openDocuments.firstIndex(where: { $0 === current }) else { return }
        selectDocument(openDocuments[(index + 1) % openDocuments.count])
    }

    public func selectPreviousTab() {
        guard openDocuments.count > 1,
              let current = currentDocument,
              let index = openDocuments.firstIndex(where: { $0 === current }) else { return }
        let previous = index == 0 ? openDocuments.count - 1 : index - 1
        selectDocument(openDocuments[previous])
    }

    /// Saves and closes one tab. Closing the active tab selects its neighbor.
    public func close(id: UUID) {
        guard let index = openDocuments.firstIndex(where: { $0.id == id }) else { return }
        let document = openDocuments[index]
        if document.isDirty {
            save(document)
        }
        autosaveTasks[id]?.cancel()
        autosaveTasks[id] = nil
        sweepUnusedImages(for: document)
        openDocuments.remove(at: index)

        if currentDocument === document {
            if openDocuments.isEmpty {
                currentDocument = nil
            } else {
                currentDocument = openDocuments[min(index, openDocuments.count - 1)]
            }
            if let currentDocument {
                editor.requestFocus(for: currentDocument.id, content: currentDocument.content)
            }
        }
        persistOpenTabs()
    }

    public func closeCurrentNote() {
        guard let currentDocument else { return }
        close(id: currentDocument.id)
    }

    /// Closes every tab except the active one, or except `keep` when one is
    /// given (the tab context menu keeps the tab that was clicked).
    public func closeOtherTabs(keeping keep: NoteDocument? = nil) {
        guard let keep = keep ?? currentDocument,
              openDocuments.contains(where: { $0 === keep }) else { return }
        for document in openDocuments where document !== keep {
            if document.isDirty {
                save(document)
            }
            autosaveTasks[document.id]?.cancel()
            autosaveTasks[document.id] = nil
            sweepUnusedImages(for: document)
        }
        openDocuments = [keep]
        currentDocument = keep
        persistOpenTabs()
        editor.requestFocus(for: keep.id, content: keep.content)
    }

    private func saveCurrentIfNeeded() {
        guard let document = currentDocument, document.isDirty else { return }
        save(document)
    }

    /// Writes the open tab set and the active note for the next launch.
    private func persistOpenTabs() {
        prefs.openNotePaths = openDocuments.compactMap {
            $0.fileURL?.standardizedFileURL.path
        }
        prefs.lastOpenNotePath = currentDocument?.fileURL?.standardizedFileURL.path
    }

    // MARK: - Saving

    public func save(_ document: NoteDocument) {
        autosaveTasks[document.id]?.cancel()
        autosaveTasks[document.id] = nil

        if document.fileURL == nil {
            document.fileURL = library.allocateURL()
        }
        guard let url = document.fileURL else { return }

        if let existing = try? String(contentsOf: url, encoding: .utf8),
           existing != document.content,
           !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            SnapshotStore.record(text: existing, for: document.id, in: library.historyURL, minInterval: prefs.snapshotInterval)
        }

        do {
            try document.content.write(to: url, atomically: true, encoding: .utf8)
            document.isDirty = false
            document.lastSavedAt = Date()
            writeMetadata(for: document)
        } catch {
            errorMessage = "Could not save: \(error.localizedDescription)"
        }
    }

    public func saveAll() {
        for document in openDocuments where document.isDirty {
            save(document)
        }
    }

    public func saveAs(_ document: NoteDocument) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = (document.fileURL?.deletingPathExtension().lastPathComponent ?? "Untitled") + ".md"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        panel.title = "Save Note As"
        panel.prompt = "Save"
        panel.message = "Choose where to save this note."

        guard panel.runModal() == .OK, let url = panel.url else { return }
        let oldURL = document.fileURL
        var contentToWrite = document.content
        if let oldURL {
            let renames = AttachmentStore.copyAssets(fromNoteAt: oldURL, toNoteAt: url)
            contentToWrite = AttachmentStore.rewritingLinks(in: document.content,
                                                            fromNoteAt: oldURL,
                                                            toNoteAt: url,
                                                            renamedFiles: renames)
        }
        if let existing = try? String(contentsOf: url, encoding: .utf8),
           existing != contentToWrite,
           !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            SnapshotStore.record(text: existing, for: document.id, in: library.historyURL, minInterval: prefs.snapshotInterval)
        }
        do {
            try contentToWrite.write(to: url, atomically: true, encoding: .utf8)
            document.content = contentToWrite
            document.fileURL = url
            document.isDirty = false
            document.lastSavedAt = Date()
            recordRecent(url)
            prefs.moveScrollPosition(from: oldURL, to: url)
            persistOpenTabs()
        } catch {
            errorMessage = "Could not save: \(error.localizedDescription)"
        }
    }

    public func revert(_ document: NoteDocument) {
        guard let url = document.fileURL else { return }
        document.content = library.readText(at: url)
        document.isDirty = false
        statusMessage = "Reverted to last saved version"
    }

    // MARK: - Exporting

    /// Exports the current contents of an open note, including unsaved edits.
    public func export(_ document: NoteDocument, as format: ExportFormat) {
        export(content: document.content,
               title: document.displayTitle,
               as: format,
               assetBaseURL: document.fileURL?.deletingLastPathComponent())
    }

    /// Exports a note from disk, or from its open tab when it has unsaved edits.
    public func exportNote(at url: URL, as format: ExportFormat) {
        let openDocument = document(for: url)
        let content = openDocument?.content ?? library.readText(at: url)
        let title = openDocument?.displayTitle
            ?? NoteTitle.title(in: content,
                               fallback: url.deletingPathExtension().lastPathComponent)
        export(content: content,
               title: title,
               as: format,
               assetBaseURL: url.deletingLastPathComponent())
    }

    private func export(content: String,
                        title: String,
                        as format: ExportFormat,
                        assetBaseURL: URL?) {
        guard let url = NoteExporter.chooseDestination(title: title, format: format) else {
            return
        }
        do {
            try NoteExporter.write(content: content,
                                   title: title,
                                   format: format,
                                   to: url,
                                   style: .current,
                                   assetBaseURL: assetBaseURL)
            statusMessage = "Exported \(format.displayName) to \(url.lastPathComponent)"
        } catch {
            errorMessage = "Could not export: \(error.localizedDescription)"
        }
    }

    @discardableResult
    public func deleteNote(_ document: NoteDocument) -> Bool {
        guard let url = document.fileURL else {
            close(id: document.id)
            return true
        }
        return deleteNotes(at: [url])
    }

    /// Deletes a note identified by its file URL, whether or not it is open.
    @discardableResult
    public func deleteNote(at url: URL) -> Bool {
        deleteNotes(at: [url])
    }

    /// Moves one or more notes to the Trash after a single confirmation.
    /// Returns true when the user confirmed and at least one note was removed.
    @discardableResult
    public func deleteNotes(at urls: [URL]) -> Bool {
        let notes = uniqueNotes(at: urls)
        guard !notes.isEmpty else { return false }

        let alert = NSAlert()
        if notes.count == 1, let url = notes.first {
            let title = document(for: url)?.displayTitle
                ?? url.deletingPathExtension().lastPathComponent
            alert.messageText = "Delete “\(title)”?"
            alert.informativeText = "The note and its pictures will be moved to the Trash."
        } else {
            alert.messageText = "Delete \(notes.count) notes?"
            alert.informativeText = "The notes and their pictures will be moved to the Trash."
        }
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning
        guard alert.runModal() == .alertFirstButtonReturn else { return false }

        return removeNotes(notes)
    }

    /// Deletes notes that a view already confirmed, for example in a
    /// state-driven confirmation dialog. This skips the modal alert, so the
    /// view can update its List selection once, after the store has settled.
    @discardableResult
    public func deleteConfirmedNotes(at urls: [URL]) -> Bool {
        let notes = uniqueNotes(at: urls)
        guard !notes.isEmpty else { return false }
        return removeNotes(notes)
    }

    private func uniqueNotes(at urls: [URL]) -> [URL] {
        var notes: [URL] = []
        for url in urls.map(\.standardizedFileURL) where !notes.contains(url) {
            notes.append(url)
        }
        return notes
    }

    private func removeNotes(_ notes: [URL]) -> Bool {
        var deleted = 0
        for url in notes {
            do {
                MetadataStore.remove(for: url)
                let assets = AttachmentStore.assetsDirectory(forNoteAt: url)
                if FileManager.default.fileExists(atPath: assets.path) {
                    try? FileManager.default.trashItem(at: assets, resultingItemURL: nil)
                }
                try trashNote(url)
                if let document = document(for: url) {
                    // Never let a close during deletion write the note back.
                    autosaveTasks[document.id]?.cancel()
                    autosaveTasks[document.id] = nil
                    document.isDirty = false
                    close(id: document.id)
                }
                deleted += 1
            } catch {
                errorMessage = "Could not delete: \(error.localizedDescription)"
            }
        }

        guard deleted > 0 else { return false }
        libraryRevision += 1
        statusMessage = deleted == 1 ? "Note deleted" : "Deleted \(deleted) notes"
        return true
    }

    // MARK: - Editing

    public func contentDidChange(_ document: NoteDocument) {
        document.isDirty = true
        guard prefs.autosaveEnabled else { return }
        autosaveTasks[document.id]?.cancel()
        let work = DispatchWorkItem { [weak self, weak document] in
            guard let self, let document else { return }
            Task { @MainActor in
                self.save(document)
            }
        }
        autosaveTasks[document.id] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + prefs.autosaveDelay, execute: work)
    }

    /// Applies a content change made outside the text view and makes it
    /// undoable, so Command-Z restores the previous note.
    private func setDocumentContent(_ newContent: String,
                                    in document: NoteDocument,
                                    actionName: String) {
        let previous = document.content
        guard previous != newContent else { return }
        document.content = newContent
        contentDidChange(document)
        undoManager.registerUndo(withTarget: self) { store in
            store.setDocumentContent(previous, in: document, actionName: actionName)
        }
        undoManager.setActionName(actionName)
    }

    /// Copies a chosen picture into the note's hidden assets folder and
    /// inserts one Markdown line at the caret.
    public func insertImage(for document: NoteDocument) {
        guard document === currentDocument else { return }
        guard document.fileURL != nil else {
            statusMessage = "Save the note before adding an image"
            return
        }

        let panel = NSOpenPanel()
        panel.title = "Insert Image"
        panel.prompt = "Insert"
        panel.message = "Choose an image to add to this note."
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let sourceURL = panel.url else { return }
        guard let altText = askForImageDescription(
            defaultValue: sourceURL.deletingPathExtension().lastPathComponent
        ) else { return }

        insertImages([.file(sourceURL)], in: document, altText: altText)
    }

    /// Asks for a short description. Cancel stops the insert before any file
    /// is copied into the library.
    private func askForImageDescription(defaultValue: String) -> String? {
        let alert = NSAlert()
        alert.messageText = "Describe the image"
        alert.informativeText = "VoiceOver reads the description. It also appears if the picture goes missing."
        alert.addButton(withTitle: "Insert")
        alert.addButton(withTitle: "Cancel")

        let field = NSTextField(string: defaultValue)
        field.placeholderString = "Image description"
        field.frame = NSRect(x: 0, y: 0, width: 280, height: 24)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field

        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Stores pictures from the clipboard or a drag, then inserts them as
    /// Markdown. Returns true when at least one picture was added.
    @discardableResult
    public func insertImages(_ inputs: [NoteImageInput],
                             in document: NoteDocument,
                             at index: Int? = nil,
                             altText: String? = nil) -> Bool {
        guard document === currentDocument else { return false }
        guard let noteURL = document.fileURL else {
            statusMessage = "Save the note before adding an image"
            return false
        }

        var inserted = 0
        for input in inputs {
            do {
                let asset: NoteAsset
                let alt: String
                switch input {
                case .file(let url):
                    asset = try AttachmentStore.storeImage(at: url, forNoteAt: noteURL)
                    alt = altText ?? url.deletingPathExtension().lastPathComponent
                case .data(let data, let ext):
                    asset = try AttachmentStore.storeImage(data: data,
                                                           fileExtension: ext,
                                                           forNoteAt: noteURL)
                    alt = altText ?? "Pasted image"
                }
                // The first picture goes where it was dropped. Later ones
                // follow at the caret, after the previous line.
                let location = inserted == 0 ? index : nil
                if editor.insertImageMarkdown(alt: alt,
                                              path: asset.relativePath,
                                              at: location) {
                    inserted += 1
                }
            } catch {
                errorMessage = "Could not add the image: \(error.localizedDescription)"
            }
        }

        guard inserted > 0 else { return false }
        statusMessage = inserted == 1 ? "Image added" : "Added \(inserted) images"
        return true
    }

    /// Asks for an HTTPS image link, downloads it once, and inserts the local
    /// Markdown line at the caret.
    public func insertRemoteImage(for document: NoteDocument) {
        guard document === currentDocument else { return }
        guard document.fileURL != nil else {
            statusMessage = "Save the note before adding an image"
            return
        }

        let alert = NSAlert()
        alert.messageText = "Insert network image"
        alert.informativeText = "Paste an HTTPS link. The image downloads once and is saved beside the note."
        alert.addButton(withTitle: "Insert")
        alert.addButton(withTitle: "Cancel")

        let pasted = NSPasteboard.general.string(forType: .string) ?? ""
        let urlField = NSTextField(string: pasted.hasPrefix("https://") ? pasted : "")
        urlField.placeholderString = "https://example.com/photo.png"
        let altField = NSTextField(string: "")
        altField.placeholderString = "Description (optional)"

        let container = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 56))
        urlField.frame = NSRect(x: 0, y: 32, width: 320, height: 24)
        altField.frame = NSRect(x: 0, y: 0, width: 320, height: 24)
        container.addSubview(urlField)
        container.addSubview(altField)
        alert.accessoryView = container
        alert.window.initialFirstResponder = urlField

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let text = urlField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text), url.scheme?.lowercased() == "https" else {
            errorMessage = RemoteImageError.insecure.localizedDescription
            return
        }
        let alt = altField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        Task { await insertRemoteImage(url: url, in: document, alt: alt) }
    }

    /// The network half of Insert Network Image, separate so it can be tested
    /// without a modal.
    public func insertRemoteImage(url: URL,
                                  in document: NoteDocument,
                                  alt: String = "") async {
        guard document === currentDocument,
              let noteURL = document.fileURL else { return }

        statusMessage = "Downloading image…"
        do {
            let cleanAlt = alt.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = cleanAlt.isEmpty ? remoteImageName(url) : cleanAlt
            let asset = try await downloadRemoteImage(url, alt: name, forNoteAt: noteURL)
            if editor.insertImageMarkdown(alt: name, path: asset.relativePath) {
                statusMessage = "Image added"
            }
        } catch {
            errorMessage = "Could not add the image: \(error.localizedDescription)"
        }
    }

    /// Asks for the file behind a missing picture, copies it beside the note,
    /// and rewrites the link.
    public func locateImage(forPath path: String, alt: String, in document: NoteDocument) {
        guard document === currentDocument, document.fileURL != nil else { return }

        let panel = NSOpenPanel()
        panel.title = "Locate Image"
        panel.prompt = "Link"
        panel.message = "Choose the missing picture. It is copied into the note's folder."
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let sourceURL = panel.url else { return }

        do {
            if try relinkImage(path: path, at: sourceURL, in: document) {
                statusMessage = "Image linked"
            } else {
                statusMessage = "No matching image link"
            }
        } catch {
            errorMessage = "Could not link the image: \(error.localizedDescription)"
        }
    }

    @discardableResult
    func relinkImage(path: String, at sourceURL: URL, in document: NoteDocument) throws -> Bool {
        guard document === currentDocument,
              let noteURL = document.fileURL else { return false }
        let asset = try AttachmentStore.storeImage(at: sourceURL, forNoteAt: noteURL)
        let updated = MarkdownImage.replacingImageLinks(in: document.content,
                                                        path: path,
                                                        with: asset.relativePath)
        guard updated != document.content else { return false }
        setDocumentContent(updated, in: document, actionName: "Locate Image")
        return true
    }

    /// Downloads a remote picture the person clicked, stores it beside the
    /// note, and rewrites the link to the local file.
    ///
    /// Nothing runs until the click. HTTPS only, 8 s, 15 MB, and the bytes
    /// must decode as an image before anything is written.
    public func saveRemoteImage(_ remoteURL: URL,
                                alt: String,
                                in document: NoteDocument) async {
        guard document === currentDocument else { return }
        guard let noteURL = document.fileURL else {
            statusMessage = "Save the note before adding an image"
            return
        }
        guard remoteURL.scheme?.lowercased() == "https" else {
            errorMessage = RemoteImageError.insecure.localizedDescription
            return
        }

        statusMessage = "Saving image…"
        do {
            let asset = try await downloadRemoteImage(remoteURL, alt: alt, forNoteAt: noteURL)
            let updated = MarkdownImage.replacingRemoteImageLinks(
                in: document.content,
                url: remoteURL,
                with: asset.relativePath
            )
            guard updated != document.content else {
                statusMessage = "The image link changed; nothing was saved"
                return
            }
            setDocumentContent(updated, in: document, actionName: "Save Remote Image")
            statusMessage = "Image saved to the note"
        } catch {
            errorMessage = "Could not save the image: \(error.localizedDescription)"
        }
    }

    private func downloadRemoteImage(_ remoteURL: URL,
                                     alt: String,
                                     forNoteAt noteURL: URL) async throws -> NoteAsset {
        guard remoteURL.scheme?.lowercased() == "https" else {
            throw RemoteImageError.insecure
        }
        let (data, mimeType) = try await fetchRemoteImage(remoteURL)
        guard data.count <= 15_000_000 else {
            throw RemoteImageError.tooLarge
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              CGImageSourceCreateImageAtIndex(source, 0, nil) != nil else {
            throw RemoteImageError.invalidImage
        }

        let ext = imageExtension(for: mimeType, url: remoteURL)
        let cleanAlt = alt.trimmingCharacters(in: .whitespacesAndNewlines)
        return try AttachmentStore.storeImage(
            data: data,
            fileExtension: ext,
            preferredName: cleanAlt.isEmpty ? remoteImageName(remoteURL) : cleanAlt,
            forNoteAt: noteURL
        )
    }

    private func remoteImageName(_ url: URL) -> String {
        let raw = url.deletingPathExtension().lastPathComponent
        let decoded = (raw.removingPercentEncoding ?? raw)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return decoded.isEmpty ? "Remote image" : decoded
    }

    private func imageExtension(for mimeType: String?, url: URL) -> String {
        if let mimeType,
           let type = UTType(mimeType: mimeType),
           type.conforms(to: .image),
           let ext = type.preferredFilenameExtension {
            return ext
        }
        let ext = url.pathExtension.lowercased()
        return ext.isEmpty ? "png" : ext
    }

    /// The one network call the image feature makes, and only after a click.
    nonisolated static func fetchRemoteImage(_ url: URL) async throws -> (Data, String?) {
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        guard let finalURL = response.url,
              finalURL.scheme?.lowercased() == "https" else {
            throw RemoteImageError.insecure
        }
        return (data, response.mimeType)
    }

    /// Pictures in the note's folder that no note in that folder links to.
    ///
    /// The folder is shared only when two note names sanitize to the same
    /// string, so every note in the directory counts as a reference.
    func unusedImageFiles(for document: NoteDocument) -> [URL] {
        guard let noteURL = document.fileURL else { return [] }
        let files = AttachmentStore.assetFiles(forNoteAt: noteURL)
        guard !files.isEmpty else { return [] }

        let folderName = AttachmentStore.assetsDirectory(forNoteAt: noteURL).lastPathComponent
        let directory = noteURL.deletingLastPathComponent()
        var references = document.content
        for url in library.notes(in: directory)
        where url.standardizedFileURL != noteURL.standardizedFileURL {
            if let open = self.document(for: url) {
                references += "\n" + open.content
            } else {
                references += "\n" + library.readText(at: url)
            }
        }
        return files.filter { url in
            !references.contains("\(folderName)/\(url.lastPathComponent)")
        }
    }

    /// Removes pictures the note no longer uses, after a confirmation.
    public func cleanUpUnusedImages(for document: NoteDocument) {
        guard document === currentDocument else { return }
        let unused = unusedImageFiles(for: document)
        guard !unused.isEmpty else {
            statusMessage = "No unused images"
            return
        }
        guard confirmRemoving(unused.count, scope: "from this note") else { return }
        let removed = trashImages(unused)
        statusMessage = removed == 1
            ? "Removed 1 unused image"
            : "Removed \(removed) unused images"
    }

    /// Removes every unused picture in the library, after a confirmation.
    public func cleanUpUnusedImagesInLibrary() {
        let unused = unusedImagesInLibrary()
        guard !unused.isEmpty else {
            statusMessage = "No unused images"
            return
        }
        guard confirmRemoving(unused.count, scope: "from the library") else { return }
        let removed = trashImages(unused)
        statusMessage = removed == 1
            ? "Removed 1 unused image"
            : "Removed \(removed) unused images"
    }

    /// Unused pictures across every note in the library, de-duplicated.
    func unusedImagesInLibrary() -> [URL] {
        var seen = Set<URL>()
        var unused: [URL] = []
        for noteURL in library.noteFiles() {
            let document: NoteDocument
            if let open = self.document(for: noteURL) {
                document = open
            } else {
                document = NoteDocument(content: library.readText(at: noteURL),
                                        fileURL: noteURL)
            }
            for url in unusedImageFiles(for: document)
            where seen.insert(url.standardizedFileURL).inserted {
                unused.append(url)
            }
        }
        return unused
    }

    private func confirmRemoving(_ count: Int, scope: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = count == 1
            ? "Remove 1 unused image \(scope)?"
            : "Remove \(count) unused images \(scope)?"
        alert.informativeText = "They move to the Trash. Images a note still uses stay."
        alert.addButton(withTitle: "Remove")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// Silent cleanup for tab close and quit, when undo is gone anyway.
    private func sweepUnusedImages(for document: NoteDocument) {
        let unused = unusedImageFiles(for: document)
        guard !unused.isEmpty else { return }
        _ = trashImages(unused)
    }

    @discardableResult
    private func trashImages(_ urls: [URL]) -> Int {
        var removed = 0
        var directories = Set<URL>()
        for url in urls {
            do {
                try trashImage(url)
                removed += 1
                directories.insert(url.deletingLastPathComponent())
            } catch {
                errorMessage = "Could not remove an unused image: \(error.localizedDescription)"
            }
        }
        for directory in directories {
            let remaining = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
            if remaining.isEmpty {
                try? FileManager.default.removeItem(at: directory)
            }
        }
        return removed
    }

    // MARK: - Search

    public var isSearching: Bool {
        !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func performSearch() {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            searchResults = []
            return
        }
        var notes: [SearchableNote] = []
        var openURLs = Set<URL>()
        for document in openDocuments {
            if let url = document.fileURL {
                openURLs.insert(url.standardizedFileURL)
            }
            notes.append(SearchableNote(id: document.id,
                                        title: document.displayTitle,
                                        fileURL: document.fileURL,
                                        content: document.content))
        }
        for url in library.noteFiles() where !openURLs.contains(url.standardizedFileURL) {
            notes.append(SearchableNote(title: url.deletingPathExtension().lastPathComponent,
                                       fileURL: url,
                                       content: library.readText(at: url)))
        }
        searchResults = SearchService.search(query: query, in: notes)
    }

    public func openSearchResult(_ result: SearchResult) {
        if let document = openDocuments.first(where: { $0.id == result.noteID })
            ?? result.fileURL.flatMap({ document(for: $0) }) {
            if currentDocument !== document {
                selectDocument(document, focusEditor: false)
            }
            editor.selectMatch(of: searchQuery, line: result.lineNumber, in: document.content)
            return
        }

        guard let url = result.fileURL else { return }
        open(urls: [url], focusEditor: false)
        if let document = currentDocument {
            editor.selectMatch(of: searchQuery, line: result.lineNumber, in: document.content)
        }
    }

    /// The open document for a file URL, if that note is open as a tab.
    public func document(for url: URL) -> NoteDocument? {
        let target = url.standardizedFileURL
        return openDocuments.first {
            $0.fileURL?.standardizedFileURL == target
        }
    }

    public func isOpen(_ url: URL) -> Bool {
        document(for: url) != nil
    }

    // MARK: - Folders and tags

    /// Bumped whenever the library on disk changes, so panels refresh.
    @Published public var libraryRevision = 0 {
        didSet {
            guard !isApplyingRemoteLibraryChange else { return }
            NotificationCenter.default.post(name: Self.libraryDidChange, object: self)
        }
    }

    public func folders() -> [NoteFolder] {
        library.folders()
    }

    public func notes(in folder: URL?) -> [URL] {
        library.notes(in: folder)
    }

    public func notes(tagged tag: String) -> [URL] {
        library.notes(tagged: tag)
    }

    /// Note files that carry a tag, including open tabs that have not been
    /// saved to disk yet.
    public func noteURLs(tagged tag: String) -> [URL] {
        var urls = library.notes(tagged: tag)
        for document in openDocuments where document.tags.contains(tag) {
            guard let url = document.fileURL,
                  !urls.contains(where: { $0.standardizedFileURL == url.standardizedFileURL })
            else { continue }
            urls.append(url)
        }
        return urls
    }

    public func tagCounts() -> [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        for entry in library.tagCounts() {
            counts[entry.tag] = entry.count
        }
        // An open tab may not be on disk yet, so count its tags as well.
        let savedURLs = Set(library.noteFiles().map { $0.standardizedFileURL })
        for document in openDocuments {
            if let url = document.fileURL, savedURLs.contains(url.standardizedFileURL) {
                for tag in document.tags {
                    let onDisk = MetadataStore.read(for: url).tags
                    if !onDisk.contains(tag) { counts[tag, default: 0] += 1 }
                }
            } else {
                for tag in document.tags { counts[tag, default: 0] += 1 }
            }
        }
        return counts
            .map { (tag: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                if lhs.count == rhs.count { return lhs.tag < rhs.tag }
                return lhs.count > rhs.count
            }
    }

    /// The folder a note is filed in (nil = library root).
    public func folder(of document: NoteDocument) -> URL? {
        guard let url = document.fileURL else { return nil }
        return NoteFolder.folder(of: url, in: library)
    }

    @discardableResult
    public func createFolder(named name: String) -> NoteFolder? {
        guard let folder = try? library.createFolder(named: name) else {
            errorMessage = "Could not create folder."
            return nil
        }
        libraryRevision += 1
        statusMessage = "Created folder “\(folder.name)”"
        return folder
    }

    public func renameFolder(_ folder: NoteFolder, to name: String) {
        // Resolve these while the old folder still exists; /var and /private/var
        // do not normalize once the path is gone.
        let wasSelected = selectedFolder.map { samePath($0, folder.url) } ?? false
        let openNotes = openDocuments.compactMap { document -> (NoteDocument, URL)? in
            guard let url = document.fileURL,
                  let oldFolder = NoteFolder.folder(of: url, in: library),
                  samePath(oldFolder, folder.url) else { return nil }
            return (document, url)
        }
        let resolvedFolder = folder.url.standardizedFileURL.resolvingSymlinksInPath()
        let oldNotes = library.notes(in: folder.url)

        do {
            let renamed = try library.renameFolder(folder, to: name)
            if wasSelected {
                selectedFolder = renamed.url
            }
            for oldURL in oldNotes {
                prefs.moveScrollPosition(
                    from: oldURL,
                    to: renamed.url.appendingPathComponent(oldURL.lastPathComponent)
                )
            }
            for (document, url) in openNotes {
                let resolvedURL = url.standardizedFileURL.resolvingSymlinksInPath()
                let suffix = resolvedURL.path.dropFirst(resolvedFolder.path.count)
                document.fileURL = URL(fileURLWithPath: renamed.url.path + suffix)
            }
            persistOpenTabs()
            libraryRevision += 1
            statusMessage = "Renamed folder to “\(renamed.name)”"
        } catch {
            errorMessage = "Could not rename folder: \(error.localizedDescription)"
        }
    }

    public func deleteFolder(_ folder: NoteFolder) {
        let wasSelected = selectedFolder.map { samePath($0, folder.url) } ?? false
        let openNotes = openDocuments.compactMap { document -> (NoteDocument, URL)? in
            guard let url = document.fileURL else { return nil }
            return (document, url)
        }
        do {
            let moves = try library.deleteFolder(folder)
            for (oldURL, newURL) in moves {
                prefs.moveScrollPosition(from: oldURL, to: newURL)
            }
            if wasSelected {
                selectedFolder = nil
            }
            for (document, url) in openNotes {
                if let move = moves.first(where: { $0.key.lastPathComponent == url.lastPathComponent }) {
                    document.fileURL = move.value
                }
            }
            persistOpenTabs()
            libraryRevision += 1
            statusMessage = "Deleted folder “\(folder.name)”"
        } catch {
            errorMessage = "Could not delete folder: \(error.localizedDescription)"
        }
    }

    /// URL equality that ignores trailing slashes and `/var` vs `/private/var`.
    private func samePath(_ lhs: URL, _ rhs: URL) -> Bool {
        lhs.standardizedFileURL.resolvingSymlinksInPath().path
            == rhs.standardizedFileURL.resolvingSymlinksInPath().path
    }

    private func sameFolder(_ lhs: URL?, _ rhs: URL?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil):
            return true
        case let (lhs?, rhs?):
            return samePath(lhs, rhs)
        default:
            return false
        }
    }

    /// Renames a note. The file is renamed and the line that provides the note's
    /// displayed title is updated too, so the new name shows up everywhere.
    public func rename(_ document: NoteDocument, to newName: String) {
        guard let source = document.fileURL else {
            statusMessage = "Save the note before renaming it"
            return
        }
        let clean = cleanedNoteName(newName)
        guard !clean.isEmpty else { return }
        let oldTitle = NoteTitle.title(in: document.content,
                                       fallback: source.deletingPathExtension().lastPathComponent)
        guard clean != oldTitle else {
            statusMessage = "Name unchanged"
            return
        }
        do {
            let destination = try library.renameNote(source, to: clean)
            prefs.moveScrollPosition(from: source, to: destination)
            document.fileURL = destination
            // The note keeps the name the user asked for, even if the file had
            // to receive a numeric suffix to avoid overwriting another note.
            let renames = AttachmentStore.carryAssets(fromNoteAt: source,
                                                      toNoteAt: destination)
            let titled = NoteTitle.replacingTitle(in: document.content, with: clean)
            let updatedContent = AttachmentStore.rewritingLinks(in: titled,
                                                                fromNoteAt: source,
                                                                toNoteAt: destination,
                                                                renamedFiles: renames)
            let contentChanged = updatedContent != document.content
            document.content = updatedContent
            if contentChanged || document.isDirty {
                try updatedContent.write(to: destination, atomically: true, encoding: .utf8)
                document.isDirty = false
                document.lastSavedAt = Date()
            }
            writeMetadata(for: document)
            persistOpenTabs()
            libraryRevision += 1
            statusMessage = "Renamed to “\(clean)”"
            undoManager.registerUndo(withTarget: self) { store in
                store.rename(document, to: oldTitle)
            }
            undoManager.setActionName("Rename")
        } catch {
            errorMessage = "Could not rename: \(error.localizedDescription)"
        }
    }

    /// Renames a note identified by its file URL, whether or not it is open.
    public func renameNote(at url: URL, to newName: String) {
        if let document = document(for: url) {
            rename(document, to: newName)
            return
        }
        let clean = cleanedNoteName(newName)
        guard !clean.isEmpty else { return }
        let text = library.readText(at: url)
        let oldTitle = NoteTitle.title(in: text,
                                       fallback: url.deletingPathExtension().lastPathComponent)
        guard clean != oldTitle else {
            statusMessage = "Name unchanged"
            return
        }
        do {
            let destination = try library.renameNote(url, to: clean)
            prefs.moveScrollPosition(from: url, to: destination)
            let renames = AttachmentStore.carryAssets(fromNoteAt: url,
                                                      toNoteAt: destination)
            let titled = NoteTitle.replacingTitle(in: text, with: clean)
            let updatedText = AttachmentStore.rewritingLinks(in: titled,
                                                             fromNoteAt: url,
                                                             toNoteAt: destination,
                                                             renamedFiles: renames)
            if updatedText != text {
                try updatedText.write(to: destination, atomically: true, encoding: .utf8)
            }
            libraryRevision += 1
            statusMessage = "Renamed to “\(clean)”"
        } catch {
            errorMessage = "Could not rename: \(error.localizedDescription)"
        }
    }

    /// Keeps names safe to use as a file name and as a single title line.
    private func cleanedNoteName(_ name: String) -> String {
        name.components(separatedBy: .newlines)
            .joined(separator: " ")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Moves a note into a folder (or back to the library root).
    @discardableResult
    public func move(_ document: NoteDocument, to folder: URL?) -> Bool {
        guard let source = document.fileURL else {
            statusMessage = "Save the note before filing it"
            return false
        }
        let oldFolder = NoteFolder.folder(of: source, in: library)
        guard !sameFolder(oldFolder, folder) else { return false }
        do {
            let destination = try library.moveNote(source, to: folder)
            prefs.moveScrollPosition(from: source, to: destination)
            document.fileURL = destination
            writeMetadata(for: document)
            persistOpenTabs()
            libraryRevision += 1
            statusMessage = folder.map { "Filed in “\($0.lastPathComponent)”" } ?? "Moved out of its folder"
            undoManager.registerUndo(withTarget: self) { store in
                store.move(document, to: oldFolder)
            }
            undoManager.setActionName("Move Note")
            return true
        } catch {
            errorMessage = "Could not move note: \(error.localizedDescription)"
            return false
        }
    }

    /// Moves a note identified by its file URL, whether or not it is open.
    /// Returns the new URL so a drop can keep the moved row selected.
    @discardableResult
    public func moveNote(at url: URL, to folder: URL?) -> URL? {
        let source = url.standardizedFileURL
        if let document = document(for: source) {
            guard let currentURL = document.fileURL else {
                statusMessage = "Save the note before filing it"
                return nil
            }
            let oldFolder = NoteFolder.folder(of: currentURL, in: library)
            guard !sameFolder(oldFolder, folder) else { return nil }
            return move(document, to: folder) ? document.fileURL : nil
        }

        let oldFolder = NoteFolder.folder(of: source, in: library)
        guard !sameFolder(oldFolder, folder) else { return nil }
        do {
            let destination = try library.moveNote(source, to: folder)
            prefs.moveScrollPosition(from: source, to: destination)
            libraryRevision += 1
            statusMessage = folder.map { "Filed in “\($0.lastPathComponent)”" } ?? "Moved out of its folder"
            undoManager.registerUndo(withTarget: self) { store in
                store.moveNote(at: destination, to: oldFolder)
            }
            undoManager.setActionName("Move Note")
            return destination
        } catch {
            errorMessage = "Could not move note: \(error.localizedDescription)"
            return nil
        }
    }

    /// Moves several notes as one undoable action for drag and drop.
    @discardableResult
    public func moveNotes(at urls: [URL], to folder: URL?) -> [URL: URL] {
        var unique: [URL] = []
        for url in urls.map(\.standardizedFileURL) where !unique.contains(url) {
            unique.append(url)
        }
        let movable = unique.filter { url in
            let currentURL = document(for: url)?.fileURL ?? url
            let oldFolder = NoteFolder.folder(of: currentURL, in: library)
            return !sameFolder(oldFolder, folder)
        }
        guard !movable.isEmpty else { return [:] }

        undoManager.beginUndoGrouping()
        var moved: [URL: URL] = [:]
        for url in movable {
            if let destination = moveNote(at: url, to: folder) {
                moved[url] = destination
            }
        }
        undoManager.endUndoGrouping()
        if !moved.isEmpty {
            undoManager.setActionName(moved.count == 1 ? "Move Note" : "Move Notes")
        }
        return moved
    }

    /// Replaces the tags of a note and stores them next to the file.
    public func setTags(_ tags: [String], for document: NoteDocument) {
        let clean = tags
            .map { MetadataStore.normaliseTag($0) }
            .filter { !$0.isEmpty }
            .reduce(into: [String]()) { result, tag in
                if !result.contains(tag) { result.append(tag) }
            }
        document.tags = clean
        writeMetadata(for: document)
        libraryRevision += 1
    }

    public func addTag(_ tag: String, to document: NoteDocument) {
        let clean = MetadataStore.normaliseTag(tag)
        guard !clean.isEmpty, !document.tags.contains(clean) else { return }
        setTags(document.tags + [clean], for: document)
    }

    public func removeTag(_ tag: String, from document: NoteDocument) {
        setTags(document.tags.filter { $0 != tag }, for: document)
    }

    /// Runs the action chosen in the shared naming sheet.
    public func applyNaming(_ request: NamingRequest, name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        switch request.kind {
        case .renameDocument(let document):
            rename(document, to: clean)
        case .renameNote(let url):
            renameNote(at: url, to: clean)
        case .renameFolder(let folder):
            renameFolder(folder, to: clean)
        case .newFolder:
            guard let folder = createFolder(named: clean) else { return }
            selectedFolder = folder.url
            selectedTag = nil
        case .addTag(let document):
            addTag(clean, to: document)
        }
    }

    /// Persists the tags of a note next to its file (if it lives in the library).
    private func writeMetadata(for document: NoteDocument) {
        guard let url = document.fileURL else { return }
        guard url.standardizedFileURL.path.hasPrefix(library.notesURL.standardizedFileURL.path) else { return }
        let folderName = NoteFolder.folder(of: url, in: library)?.lastPathComponent
        MetadataStore.write(NoteMetadata(tags: document.tags, filedIn: folderName), for: url)
    }

    // MARK: - History

    public func snapshots(for document: NoteDocument) -> [Snapshot] {
        SnapshotStore.list(for: document.id, in: library.historyURL)
    }

    public func restore(_ snapshot: Snapshot, into document: NoteDocument) {
        let text = SnapshotStore.text(of: snapshot)
        document.content = text
        document.isDirty = true
        statusMessage = "Restored version from \(snapshot.formattedDate)"
    }

    public func delete(_ snapshot: Snapshot) {
        SnapshotStore.delete(snapshot)
        statusMessage = "Version deleted"
    }
}

/// Why a clicked remote picture was not saved.
enum RemoteImageError: LocalizedError {
    case insecure
    case tooLarge
    case invalidImage

    var errorDescription: String? {
        switch self {
        case .insecure:
            return "Only HTTPS images can be saved."
        case .tooLarge:
            return "The image is too large (15 MB limit)."
        case .invalidImage:
            return "The download is not a valid image."
        }
    }
}
