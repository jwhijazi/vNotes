import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Sidebar for browsing the library: folder and tag filters, then the notes in
/// the current filter.
struct SidebarView: View {
    @EnvironmentObject private var store: NoteStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var speech = SpeechService.shared
    @ObservedObject private var prefs = Preferences.shared
    @ObservedObject private var themeStore = ThemeStore.shared

    @State private var moveTargets: [URL] = []
    @State private var moveFolderChoice: String? = nil
    @State private var dropTarget: DropTarget?
    @State private var pendingConfirmation: PendingConfirmation?
    @State private var selectedNotes: Set<URL> = []
    @State private var selectionAnchor: URL?
    @State private var hoveredURL: URL?

    private enum DropTarget: Hashable {
        case all
        case folder(URL)
    }

    /// A row selection value that cannot collide with a note file URL.
    private static let allNotesSelection = URL(string: "vnotes-filter://all")!

    private func tagSelectionURL(_ tag: String) -> URL {
        let encoded = tag.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return URL(string: "vnotes-filter://tag/\(encoded)")!
    }

    private func selectedTag(from url: URL) -> String? {
        guard url.scheme == "vnotes-filter", url.host == "tag" else { return nil }
        return url.lastPathComponent.removingPercentEncoding
    }

    private func folder(for selection: URL) -> NoteFolder? {
        let target = selection.standardizedFileURL.resolvingSymlinksInPath().path
        return store.folders().first {
            $0.url.standardizedFileURL.resolvingSymlinksInPath().path == target
        }
    }

    private enum PendingConfirmation: Identifiable {
        case deleteFolder(NoteFolder)
        case removeTag(String)
        case deleteNotes(urls: [URL], displayTitle: String)

        var id: String {
            switch self {
            case .deleteFolder(let folder): return "folder:\(folder.url.path)"
            case .removeTag(let tag): return "tag:\(tag)"
            case .deleteNotes(let urls, _):
                return "notes:" + urls.map(\.path).joined(separator: "|")
            }
        }

        var title: String {
            switch self {
            case .deleteFolder(let folder): return "Delete “\(folder.name)”?"
            case .removeTag(let tag): return "Remove “\(tag)” from all notes?"
            case .deleteNotes(let urls, let displayTitle):
                if urls.count == 1, !displayTitle.isEmpty {
                    return "Delete “\(displayTitle)”?"
                }
                return urls.count == 1 ? "Delete Note?" : "Delete \(urls.count) Notes?"
            }
        }

        var message: String {
            switch self {
            case .deleteFolder:
                return "The folder is deleted. Its notes move to the library root."
            case .removeTag:
                return "The tag is removed from every note that has it. This cannot be undone."
            case .deleteNotes(let urls, _):
                return urls.count == 1
                    ? "The note and its pictures will be moved to the Trash."
                    : "The notes and their pictures will be moved to the Trash."
            }
        }

        var confirmLabel: String {
            switch self {
            case .deleteFolder: return "Delete Folder"
            case .removeTag: return "Remove Tag"
            case .deleteNotes(let urls, _): return urls.count == 1 ? "Delete" : "Delete Notes"
            }
        }
    }

    var body: some View {
        List(selection: $selectedNotes) {
            if store.isSearching {
                searchResultsSection
            } else {
                foldersSection
                tagsSection
                notesSection
            }
        }
        .listStyle(.sidebar)
        .tint(Palette.accent)
        .contentMargins(.top, 8, for: .scrollContent)
        .scrollIndicators(.never, axes: .vertical)
        .safeAreaInset(edge: .top, spacing: 0) {
            SidebarSearchField(text: $store.searchQuery, placeholder: "Search Notes")
                .padding(.horizontal, 4)
                .padding(.top, 12)
                .padding(.bottom, 10)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            settingsRow
        }
        .toolbar {
            // The creation actions stay in one group over the library column,
            // so the toolbar keeps three groups in total and macOS 26 gives
            // them a single glass capsule. Each action also lives in the File
            // menu with a shortcut and in the sidebar context menu.
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    store.newNote()
                } label: {
                    Label("New Note", systemImage: "square.and.pencil")
                }
                .help("Create a note (Command-N)")

                Button {
                    store.namingRequest = .newFolder
                } label: {
                    Label("New Folder…", systemImage: "folder.badge.plus")
                }
                .help("Create a folder (Shift-Command-N)")

                Button {
                    store.beginAssistantNote()
                } label: {
                    Label("New Note with Assistant", systemImage: "sparkles")
                }
                .help("Create a note with the Assistant (Option-Command-N)")
            }
        }
        .onDeleteCommand {
            guard !store.isSearching else { return }
            deleteSelectedNotes()
        }
        .contextMenu {
            Button("New Note") { store.newNote() }
            Button("New Note with Assistant…") { store.beginAssistantNote() }
            Button("New Note from Web Page…") { store.beginWebNote() }
            Button("New Folder…") { store.namingRequest = .newFolder }
        }
        .sheet(isPresented: Binding(
            get: { !moveTargets.isEmpty },
            set: { if !$0 { moveTargets = [] } }
        )) {
            moveSheet
        }
        .confirmationDialog(pendingConfirmation?.title ?? "",
                            isPresented: Binding(
                                get: { pendingConfirmation != nil },
                                set: { if !$0 { pendingConfirmation = nil } }
                            ),
                            titleVisibility: .visible) {
            if let pending = pendingConfirmation {
                Button(pending.confirmLabel, role: .destructive) {
                    confirm(pending)
                }
            }
            Button("Cancel", role: .cancel) {
                pendingConfirmation = nil
            }
        } message: {
            if let pending = pendingConfirmation {
                Text(pending.message)
            }
        }
        .onAppear { syncSelectionWithSelectedDocument() }
        .onChange(of: store.selectedDocument?.fileURL) { _, _ in
            syncSelectionWithSelectedDocument()
        }
        .onChange(of: selectedNotes) { _, newValue in
            openSingleSelection(newValue)
        }
    }

    // MARK: - Search results

    private var searchResultsSection: some View {
        Section("Results") {
            if store.searchResults.isEmpty {
                ContentUnavailableView.search(text: store.searchQuery)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(store.searchResults) { result in
                    Button {
                        store.openSearchResult(result)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(result.title)
                                .lineLimit(1)
                                .fontWeight(.semibold)
                                .foregroundStyle(.primary)
                            highlightedSnippet(result.snippet)
                                .font(.callout)
                                .lineLimit(2)
                            Text("Line \(result.lineNumber)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Open") { store.openSearchResult(result) }
                        if let url = result.fileURL {
                            Button("Open in New Window") {
                                if !OpenNotesRegistry.focus(url: url) {
                                    openWindow(value: url)
                                }
                            }
                            NoteExportMenu(noteURL: url, store: store) {
                                Text("Export As")
                            }
                        }
                    }
                }
            }
        }
    }

    private func highlightedSnippet(_ snippet: String) -> Text {
        let query = store.searchQuery
        guard !query.isEmpty else {
            return Text(snippet).foregroundColor(.secondary)
        }

        var text = Text("")
        var remainder = snippet[...]
        while let range = remainder.range(of: query,
                                          options: [.caseInsensitive, .diacriticInsensitive]) {
            text = text + Text(String(remainder[..<range.lowerBound])).foregroundColor(.secondary)
            text = text + Text(String(remainder[range]))
                .bold()
                .foregroundColor(Palette.accentText)
            remainder = remainder[range.upperBound...]
        }
        return text + Text(String(remainder)).foregroundColor(.secondary)
    }

    // MARK: - Folders

    private var foldersSection: some View {
        Section("Folders") {
            folderRow(title: "All Notes",
                      folder: nil,
                      count: store.library.documentsCount(),
                      systemImage: "tray")

            ForEach(store.folders()) { folder in
                folderRow(title: folder.name,
                          folder: folder,
                          count: store.notes(in: folder.url).count,
                          systemImage: "folder")
            }
        }
    }

    private func folderRow(title: String, folder: NoteFolder?, count: Int, systemImage: String) -> some View {
        let target: DropTarget = folder.map { .folder($0.url) } ?? .all
        let isSelected = folder.map {
            store.selectedFolder == $0.url && store.selectedTag == nil
        } ?? (store.selectedFolder == nil && store.selectedTag == nil)

        return filterRow(title: title,
                         systemImage: systemImage,
                         count: count,
                         isActive: isSelected,
                         selectionTag: folder?.url ?? Self.allNotesSelection) {
            selectFolder(folder)
        }
        .onDrop(of: [UTType.vNotesNoteList, .fileURL, .url], isTargeted: Binding(
            get: { dropTarget == target },
            set: { isTargeted in
                if isTargeted {
                    dropTarget = target
                } else if dropTarget == target {
                    dropTarget = nil
                }
            }
        )) { providers in
            handleDrop(providers: providers, into: folder?.url)
        }
        .listRowBackground(
            dropTarget == target
                ? Palette.accent.opacity(0.12)
                : isSelected ? Palette.accent.opacity(0.10) : Color.clear
        )
        .contextMenu {
            if let folder {
                Button("Rename…") { store.namingRequest = .renameFolder(folder) }
                Button("Delete Folder", role: .destructive) {
                    pendingConfirmation = .deleteFolder(folder)
                }
                Divider()
            }
            Button("New Note Here") {
                if let folder { store.newNote(in: folder.url) } else { store.newNote() }
            }
        }
    }

    /// Native sidebar row for a folder or tag. The count sits on the trailing
    /// edge; the active filter is marked with the accent icon and semibold text.
    private func filterRow(title: String,
                           systemImage: String,
                           count: Int,
                           isActive: Bool,
                           selectionTag: URL,
                           action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(isActive ? Palette.accent : Color.secondary)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(title)
                .lineLimit(1)
                .fontWeight(isActive ? .semibold : .regular)
            Spacer(minLength: 4)
            Text("\(count)")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
        .tag(selectionTag)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(count) \(count == 1 ? "note" : "notes")\(isActive ? ", selected" : "")")
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { action() }
    }

    private func selectFolder(_ folder: NoteFolder?) {
        store.selectedFolder = folder?.url
        store.selectedTag = nil
        syncSelectionToFilter()
    }

    /// Accepts one or more notes dropped on a folder row and files them there.
    private func handleDrop(providers: [NSItemProvider], into folder: URL?) -> Bool {
        guard !providers.isEmpty else { return false }
        NoteDragPayload.load(from: providers) { payloads in
            dropTarget = nil
            let urls = payloads.flatMap(\.urls).map(\.standardizedFileURL)
            guard !urls.isEmpty else { return }
            let moved = store.moveNotes(at: urls, to: folder)
            let finalURLs = Set(urls.map { (moved[$0] ?? $0).standardizedFileURL })
            selectedNotes = finalURLs
            selectionAnchor = finalURLs.first
        }
        return true
    }

    // MARK: - Settings

    /// A pinned row at the bottom of the sidebar that opens the Settings
    /// scene. It sits below a divider so it reads as separate from the
    /// library, and it does not scroll with the list.
    ///
    /// The row matches the anatomy of a filter row: a 16 pt icon and a
    /// label, so it keeps the rhythm of the rows above it. The colors are
    /// set explicitly because the scene tint would otherwise color the
    /// borderless button with the accent.
    private var settingsRow: some View {
        VStack(spacing: 0) {
            Divider()
                .padding(.horizontal, 8)
                .padding(.bottom, 4)

            Button {
                openSettings()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "gearshape")
                        .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                        .frame(width: 16)
                        .accessibilityHidden(true)
                    Text("Settings")
                        .foregroundStyle(Color(nsColor: .labelColor))
                        .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("Open Settings (Command-comma)")
            .accessibilityLabel("Settings")
            .accessibilityAddTraits(.isButton)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }

    // MARK: - Tags

    private var tagsSection: some View {
        Section("Tags", isExpanded: $prefs.tagsExpanded) {
            let tags = store.tagCounts()
            if tags.isEmpty {
                Text("No tags yet. Add one to the current note.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ForEach(tags, id: \.tag) { entry in
                filterRow(title: entry.tag,
                          systemImage: "tag",
                          count: entry.count,
                          isActive: store.selectedTag == entry.tag,
                          selectionTag: tagSelectionURL(entry.tag)) {
                    toggleTag(entry.tag)
                }
                .contextMenu {
                    Button("Remove Tag From All Notes", role: .destructive) {
                        pendingConfirmation = .removeTag(entry.tag)
                    }
                }
            }
        }
    }

    private func toggleTag(_ tag: String) {
        if store.selectedTag == tag {
            store.selectedTag = nil
        } else {
            store.selectedTag = tag
            store.selectedFolder = nil
        }
        syncSelectionToFilter()
    }

    // MARK: - Notes

    private var notesSection: some View {
        Section("Notes") {
            if listedNotes.isEmpty {
                emptyNotesState
                    .listRowSeparator(.hidden)
            } else {
                ForEach(listedNotes, id: \.self) { url in
                    noteRow(url)
                        .tag(url.standardizedFileURL)
                }
            }
        }
    }

    /// ContentUnavailableView inside a sidebar List resolves its AppKit
    /// colors against the system appearance and turns black in dark mode.
    /// This keeps the same empty-state anatomy using standard text styles.
    private var emptyNotesState: some View {
        VStack(spacing: 12) {
            EmptyStateBadge(systemImage: "doc.text")

            VStack(spacing: 4) {
                Text(isLibraryEmpty ? "No Notes" : "No Notes Here")
                    .font(.headline)
                    .foregroundStyle(Color(nsColor: .labelColor))
                Text(emptyNotesDescription)
                    .font(.callout)
                    .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 8) {
                Button("New Note") { createNoteInCurrentFilter() }
                    .buttonStyle(.borderedProminent)
                Button("New Note with Assistant…") { store.beginAssistantNote() }
                    .buttonStyle(.link)
                if !isLibraryEmpty && (store.selectedFolder != nil || store.selectedTag != nil) {
                    Button("Show All Notes") { selectFolder(nil) }
                        .buttonStyle(.link)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.vertical, 20)
    }

    private var isLibraryEmpty: Bool {
        store.library.documentsCount() == 0
    }

    private var emptyNotesDescription: String {
        if isLibraryEmpty { return "Create your first note." }
        if let tag = store.selectedTag { return "No notes tagged “\(tag)”." }
        if let folder = store.selectedFolder { return "No notes in “\(folder.lastPathComponent)”." }
        return "No notes here."
    }

    private func noteRow(_ url: URL) -> some View {
        let key = url.standardizedFileURL
        let isSelected = selectedNotes.contains(key)
        let isHovered = hoveredURL == key
        let document = store.document(for: url)
        let isOpen = document != nil
        let isSpeaking = speech.speakingNoteURL?.standardizedFileURL == key
        let selectedText = Palette.onAccent
        let displayTitle = document?.displayTitle ?? title(for: url)
        let modified = modifiedDate(for: url)

        return HStack(spacing: 8) {
            Image(systemName: isSpeaking ? "waveform" : (isOpen ? "doc.text.fill" : "doc.text"))
                .foregroundStyle(isSelected ? selectedText : (isSpeaking ? Palette.accent : Color.secondary))
                .symbolEffect(.variableColor.iterative.reversing,
                              isActive: isSpeaking && !reduceMotion)
                .frame(width: 16)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                if let document {
                    OpenNoteTitle(document: document, isSelected: isSelected)
                } else {
                    Text(displayTitle)
                        .lineLimit(1)
                        .foregroundStyle(isSelected ? selectedText : Color.primary)
                }

                if store.selectedFolder == nil {
                    Text(folderName(for: url))
                        .font(.caption)
                        .foregroundStyle(isSelected
                                         ? selectedText.opacity(0.8)
                                         : .secondary)
                        .lineLimit(1)
                }
            }
            .help("\(displayTitle) — drag to a folder to file this note")

            Spacer(minLength: 0)

            modifiedCaption(label: modifiedLabel(for: modified),
                            date: modified,
                            isSelected: isSelected,
                            isHovered: isHovered)

            Menu {
                noteActions(for: url)
            } label: {
                Label("More actions for \(displayTitle)", systemImage: "ellipsis")
                    .labelStyle(.iconOnly)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isSelected ? selectedText : Color.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                    .accessibilityLabel("More actions for \(displayTitle)")
                    .accessibilityHint("Read aloud, export, open, rename, move, show in Finder, or delete this note")
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .opacity(isHovered ? 1 : 0)
            .allowsHitTesting(isHovered)
            .help("More actions for “\(displayTitle)”")
            .accessibilityLabel("More actions for \(displayTitle)")
            .accessibilityHint("Read aloud, export, open, rename, move, show in Finder, or delete this note")
        }
        .contentShape(Rectangle())
        // System keeps the native selection pill. A brand accent fills the
        // selected row so the sidebar follows the choice; the List still owns
        // selection, keyboard navigation, and VoiceOver.
        .listRowBackground(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isSelected && themeStore.accent != .system ? Palette.accent : Color.clear)
        )
        .onTapGesture {
            selectNote(url)
        }
        // Keep the working NSItemProvider drag: it still gives Finder a real
        // file URL and also carries the Transferable multi-note payload.
        .onDrag {
            dragPayload(for: url).itemProvider
        } preview: {
            dragPreview(for: dragPayload(for: url))
        }
        .onHover { hovering in
            if hovering {
                hoveredURL = key
            } else if hoveredURL == key {
                hoveredURL = nil
            }
        }
        .contextMenu {
            noteActions(for: url)
        }
        .accessibilityAction(named: Text("Open Note")) {
            selectNote(url)
        }
    }

    @ViewBuilder
    private func noteActions(for url: URL) -> some View {
        let targets = targetURLs(for: url)

        Button("Open") { store.open(urls: [url]) }
        Button("Open in New Window") {
            if !OpenNotesRegistry.focus(url: url) {
                openWindow(value: url)
            }
        }

        if targets.count == 1, let document = store.document(for: url) {
            Button("Close Tab") {
                store.close(id: document.id)
            }
        }

        if targets.count == 1 {
            let isReading = speech.isSpeaking
                && speech.speakingNoteURL?.standardizedFileURL == url.standardizedFileURL
            Button(isReading ? "Stop Reading" : "Read Aloud") {
                readAloud(url)
            }
            Button("Rename…") {
                store.namingRequest = .renameNote(at: url, name: title(for: url))
            }
            NoteExportMenu(noteURL: url, store: store) {
                Text("Export As")
            }
        }

        Button("Show in Finder") {
            NSWorkspace.shared.activateFileViewerSelecting(targets)
        }

        Divider()

        Button(targets.count == 1 ? "Move to Folder…" : "Move \(targets.count) Notes to Folder…") {
            beginMove(targets)
        }

        Divider()

        Button(targets.count == 1 ? "Delete Note" : "Delete \(targets.count) Notes",
               role: .destructive) {
            // Confirm in the view's own dialog rather than a modal alert inside
            // the menu action, then let the store choose the next tab. The
            // sidebar must not set a second selection while rows disappear:
            // doing that in the old flow sent the List into an endless diff.
            let displayTitle = targets.count == 1
                ? (store.document(for: url)?.displayTitle
                   ?? url.deletingPathExtension().lastPathComponent)
                : ""
            pendingConfirmation = .deleteNotes(urls: targets,
                                               displayTitle: displayTitle)
        }
    }

    /// Reads `url` aloud, or stops it when that note is the one being read.
    ///
    /// The note is opened first, so the row shows the speaking waveform and the
    /// note appears in the detail column. A missing voice model leads to
    /// Settings instead of doing nothing.
    private func readAloud(_ url: URL) {
        let key = url.standardizedFileURL
        if speech.isSpeaking, speech.speakingNoteURL?.standardizedFileURL == key {
            speech.stop()
            return
        }

        let model = prefs.selectedSpeechModel
        let language = prefs.selectedSpeechLanguage
        let voice = speech.effectiveVoice(for: model,
                                          language: language,
                                          preferred: prefs.speechVoice)
        guard speech.isInstalled(model), !voice.isEmpty else {
            UserDefaults.standard.set(SettingsTab.speech.rawValue, forKey: SettingsTab.storageKey)
            openSettings()
            return
        }

        if let document = store.document(for: key) {
            store.selectDocument(document)
        } else {
            store.open(urls: [key])
        }

        let text = store.document(for: key)?.content ?? store.library.readText(at: key)
        let prose = MarkdownSpeech.prose(from: text)
        guard !prose.isEmpty else {
            AccessibilityAnnouncer.announce("There is nothing to read.")
            return
        }

        speech.speak(prose,
                     model: model,
                     voice: voice,
                     language: language,
                     speed: Float(prefs.speechSpeed),
                     noteURL: key)
    }

    /// Action targets: the whole selection when the clicked row belongs to it,
    /// otherwise just the clicked row.
    private func targetURLs(for url: URL) -> [URL] {
        let key = url.standardizedFileURL
        if selectedNotes.contains(key) && selectedNotes.count > 1 {
            return Array(selectedNotes)
        }
        return [url]
    }

    private func dragPayload(for url: URL) -> NoteDragPayload {
        NoteDragPayload(urls: targetURLs(for: url).map(\.standardizedFileURL))
    }

    private func dragPreview(for payload: NoteDragPayload) -> some View {
        HStack(spacing: 8) {
            Image(systemName: payload.count > 1 ? "doc.on.doc" : "doc.text")
                .foregroundStyle(.secondary)
            Text(payload.count == 1
                 ? payload.urls.first.map { title(for: $0) } ?? "Note"
                 : "\(payload.count) Notes")
                .lineLimit(1)
            if payload.count > 1 {
                Text("\(payload.count)")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.secondary.opacity(0.15)))
            }
        }
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
    }

    private func deleteSelectedNotes() {
        guard let url = listedNotes.first(where: {
            selectedNotes.contains($0.standardizedFileURL)
        }) else { return }
        requestDeleteNotes(at: url)
    }

    private func requestDeleteNotes(at url: URL) {
        let targets = targetURLs(for: url)
        let displayTitle = targets.count == 1
            ? (store.document(for: url)?.displayTitle
               ?? url.deletingPathExtension().lastPathComponent)
            : ""
        pendingConfirmation = .deleteNotes(urls: targets,
                                           displayTitle: displayTitle)
    }

    private func confirmDeleteNotes(at targets: [URL]) {
        // Do not set the List selection by hand before or after the rows
        // change. The store already picks the next tab when the open note is
        // deleted; syncing to that one selection keeps the outline stable.
        guard store.deleteConfirmedNotes(at: targets) else { return }
        syncSelectionToFilter()
    }

    private func createNoteInCurrentFilter() {
        let folder = store.selectedFolder
        store.selectedTag = nil
        if let folder {
            store.newNote(in: folder)
        } else {
            store.newNote()
        }
    }

    private var listedNotes: [URL] {
        let base = store.selectedFolder.map { store.notes(in: $0) } ?? store.library.noteFiles()
        guard let tag = store.selectedTag else { return base }
        let tagged = Set(store.noteURLs(tagged: tag).map(\.standardizedFileURL))
        return base.filter { tagged.contains($0.standardizedFileURL) }
    }

    private func title(for url: URL) -> String {
        NoteTitle.title(in: store.library.readText(at: url),
                        fallback: url.deletingPathExtension().lastPathComponent)
    }

    private func folderName(for url: URL) -> String {
        NoteFolder.folder(of: url, in: store.library)?.lastPathComponent ?? "Library root"
    }

    @ViewBuilder
    private func modifiedCaption(label: String,
                                 date: Date,
                                 isSelected: Bool,
                                 isHovered: Bool) -> some View {
        if !label.isEmpty {
            Text(label)
                .font(.caption)
                .foregroundStyle(isSelected ? Palette.onAccent.opacity(0.8) : Color.secondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .opacity(isHovered ? 0 : 1)
                .help("Edited \(fullModifiedDate(for: date))")
                .accessibilityHidden(true)
        }
    }

    private func modifiedLabel(for date: Date) -> String {
        guard date != .distantPast else { return "" }

        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }

        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: date),
            to: calendar.startOfDay(for: Date())
        ).day ?? 0
        if days <= 0 { return "Today" }
        if days < 7 { return "\(days)d" }

        if calendar.component(.year, from: date) == calendar.component(.year, from: Date()) {
            return date.formatted(.dateTime.month(.abbreviated).day())
        }
        return date.formatted(.dateTime.year().month(.abbreviated).day())
    }

    private func modifiedDate(for url: URL) -> Date {
        if let document = store.document(for: url), let saved = document.lastSavedAt {
            return saved
        }
        return (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
            .contentModificationDate ?? .distantPast
    }

    private func fullModifiedDate(for date: Date) -> String {
        guard date != .distantPast else { return "Unknown" }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    // MARK: - Selection

    private func syncSelectionWithSelectedDocument() {
        guard let url = store.selectedDocument?.fileURL?.standardizedFileURL else { return }
        guard !selectedNotes.contains(url) else { return }
        selectedNotes = [url]
        selectionAnchor = url
    }

    /// Handles a click on a note row. The row's drag gesture keeps the List from
    /// changing selection on its own, so selection is applied here.
    private func selectNote(_ url: URL) {
        let key = url.standardizedFileURL
        let flags = NSEvent.modifierFlags

        if flags.contains(.shift),
           let anchor = selectionAnchor ?? selectedNotes.first,
           let start = listedNotes.firstIndex(where: { $0.standardizedFileURL == anchor }),
           let end = listedNotes.firstIndex(where: { $0.standardizedFileURL == key }) {
            let range = start <= end ? start...end : end...start
            selectedNotes = Set(listedNotes[range].map(\.standardizedFileURL))
            selectionAnchor = anchor
            store.open(urls: [url])
            return
        }

        if flags.contains(.command) {
            if selectedNotes.contains(key) {
                selectedNotes.remove(key)
                selectionAnchor = selectedNotes.first
            } else {
                selectedNotes.insert(key)
                selectionAnchor = key
                store.open(urls: [url])
            }
            return
        }

        selectedNotes = [key]
        selectionAnchor = key
        store.open(urls: [url])
    }

    /// Opens a note when selection arrives from somewhere other than a row
    /// click, such as arrow keys, a tab change, or the row after a delete.
    private func openSingleSelection(_ newValue: Set<URL>) {
        guard newValue.count == 1, let url = newValue.first else { return }

        if url == Self.allNotesSelection {
            selectFolder(nil)
            return
        }
        if let tag = selectedTag(from: url) {
            toggleTag(tag)
            return
        }
        if let folder = folder(for: url) {
            selectFolder(folder)
            return
        }

        guard listedNotes.contains(where: { $0.standardizedFileURL == url.standardizedFileURL }) else { return }
        if store.selectedDocument?.fileURL?.standardizedFileURL != url {
            store.open(urls: [url])
        }
    }

    /// Keeps the open note highlighted when it is still visible after a filter
    /// change, and clears the row selection when the filter hides it.
    private func syncSelectionToFilter() {
        guard let url = store.selectedDocument?.fileURL?.standardizedFileURL,
              listedNotes.contains(where: { $0.standardizedFileURL == url }) else {
            selectedNotes = []
            selectionAnchor = nil
            return
        }
        selectedNotes = [url]
        selectionAnchor = url
    }

    // MARK: - Move and confirmation

    private var moveSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(moveTargets.count == 1 ? "Move Note to Folder" : "Move \(moveTargets.count) Notes to Folder")
                .font(.headline)
            Picker("Folder", selection: $moveFolderChoice) {
                Text("No folder").tag(String?.none)
                ForEach(store.folders()) { folder in
                    Text(folder.name).tag(Optional(folder.url.path))
                }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity)
            HStack {
                Spacer()
                Button("Cancel") { moveTargets = [] }
                    .keyboardShortcut(.cancelAction)
                Button("Move") { applyMove() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 340)
        .fixedSize(horizontal: false, vertical: true)
        .vNotesNoInitialFocus()
    }

    private func beginMove(_ targets: [URL]) {
        moveFolderChoice = nil
        moveTargets = targets
    }

    private func applyMove() {
        guard !moveTargets.isEmpty else { return }
        let folder = moveFolderChoice.flatMap { path in
            store.folders().first { $0.url.path == path }?.url
        }
        let targets = moveTargets
        let moved = store.moveNotes(at: targets, to: folder)
        moveTargets = []
        moveFolderChoice = nil
        let finalURLs = Set(targets.map { (moved[$0.standardizedFileURL] ?? $0).standardizedFileURL })
        selectedNotes = finalURLs
        selectionAnchor = finalURLs.first
    }

    private func confirm(_ pending: PendingConfirmation) {
        pendingConfirmation = nil
        switch pending {
        case .deleteFolder(let folder):
            store.deleteFolder(folder)
            syncSelectionToFilter()
        case .removeTag(let tag):
            store.removeTagEverywhere(tag)
        case .deleteNotes(let urls, _):
            confirmDeleteNotes(at: urls)
        }
    }
}

/// The title of an open note, kept live while the person types, plus the
/// unsaved marker.
private struct OpenNoteTitle: View {
    @ObservedObject var document: NoteDocument
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text(document.displayTitle)
                .lineLimit(1)
                .foregroundStyle(isSelected ? Palette.onAccent : Color.primary)
                .accessibilityLabel(document.isDirty
                                    ? "\(document.displayTitle), unsaved changes"
                                    : document.displayTitle)
            if document.isDirty {
                Circle()
                    .fill(isSelected ? Palette.onAccent : Palette.accent)
                    .frame(width: 6, height: 6)
                    .help("Unsaved changes")
                    .accessibilityHidden(true)
            }
        }
    }
}

