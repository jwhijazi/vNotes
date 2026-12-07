import AppKit
import SwiftUI

/// One request to show the note-draft sheet. A nil draft starts the Generate
/// flow; a draft opens a prefilled note from an Assistant answer.
struct AssistantNoteRequest: Identifiable {
    let id = UUID()
    let draft: GeneratedNote?
}

enum AssistantNotePhase: Equatable {
    case idle
    case generating
    case ready
    case failed
}

/// The generated-note sheet. Nothing reaches the library until Create Note;
/// the draft is editable and the stream can be stopped.
struct AssistantNoteSheet: View {
    @ObservedObject private var store: NoteStore
    @ObservedObject private var providers: AssistantProviderStore
    @ObservedObject private var webStore: WebAccessStore
    @ObservedObject private var prefs = Preferences.shared
    @ObservedObject private var themeStore = ThemeStore.shared

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings

    @State private var topic: String
    @State private var length: NoteLength
    @State private var folder: URL?
    @State private var title: String
    @State private var bodyText: String
    @State private var phase: AssistantNotePhase
    @State private var errorMessage: String?
    @State private var statusMessage: String?
    @State private var generationTask: Task<Void, Never>?
    @State private var showsPreview: Bool
    @State private var previewController = EditorController()
    @State private var webURLs: [WebURLDraft] = []
    @State private var webSearchEnabled = false
    @State private var webStatusMessage: String?
    @FocusState private var topicFocused: Bool

    init(store: NoteStore,
         providers: AssistantProviderStore = .shared,
         webStore: WebAccessStore = .shared,
         topic: String = "",
         length: NoteLength = .medium,
         folder: URL? = nil,
         draft: GeneratedNote? = nil,
         phase: AssistantNotePhase = .idle,
         showsPreview: Bool = false) {
        _store = ObservedObject(wrappedValue: store)
        _providers = ObservedObject(wrappedValue: providers)
        _webStore = ObservedObject(wrappedValue: webStore)
        _topic = State(initialValue: topic)
        _length = State(initialValue: length)
        _folder = State(initialValue: folder ?? store.selectedFolder)
        _title = State(initialValue: draft?.title ?? "")
        _bodyText = State(initialValue: draft?.body ?? "")
        _phase = State(initialValue: draft == nil ? phase : .ready)
        _showsPreview = State(initialValue: showsPreview)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            form
            Divider()
            draft
            Divider()
            footer
        }
        .frame(width: 660)
        .onAppear { topicFocused = true }
        .onDisappear { generationTask?.cancel() }
    }

    private var provider: AssistantProvider? {
        providers.defaultProvider
    }

    private var providerProblem: String? {
        guard let provider else {
            return "Add a provider to start."
        }
        if provider.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Choose a model in Assistant Settings."
        }
        if provider.requiresKey && !providers.hasSavedKey(for: provider) {
            return "Add an API key in Assistant Settings."
        }
        return nil
    }

    private var canGenerate: Bool {
        providerProblem == nil
            && !topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && phase != .generating
    }

    private var canCreate: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && phase != .generating
    }

    private var bodyFont: Font {
        prefs.useMonospacedFont ? .body.monospaced() : .body
    }

    private var previewBaseFont: NSFont {
        if prefs.useMonospacedFont {
            return NSFont.monospacedSystemFont(ofSize: prefs.fontSize, weight: .regular)
        }
        return NSFont.systemFont(ofSize: prefs.fontSize)
    }

    private var linkColor: NSColor {
        let accent = Palette.accentNSColor
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return AccentColor.text(for: accent, isDark: isDark)
        }
    }

    private var canPreview: Bool {
        phase != .generating
            && (!title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private var previewSource: String {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBody = bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanTitle.isEmpty { return cleanBody }
        if cleanBody.isEmpty { return "# \(cleanTitle)" }
        return "# \(cleanTitle)\n\n\(cleanBody)"
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(.secondary)
                Text("New Note with Assistant")
                    .font(.headline)
                Spacer()
            }

            if let provider {
                HStack(spacing: 8) {
                    ProviderMark(provider: provider)

                    Text(provider.name)
                        .font(.callout)

                    if !provider.model.isEmpty {
                        Text("· \(provider.model)")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer()

                    Text(provider.kind.displayName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let providerProblem {
                    HStack(spacing: 8) {
                        Text(providerProblem)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Button("Open Assistant Settings") {
                            openAssistantSettings()
                        }
                        .controlSize(.mini)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    Text(providerProblem ?? "No provider configured.")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button("Open Assistant Settings") {
                        openAssistantSettings()
                    }
                    .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    // MARK: - Form

    private var form: some View {
        Form {
            Section {
                ZStack(alignment: .topLeading) {
                    if topic.isEmpty {
                        Text("A short guide to water conservation")
                            .font(.body)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }

                    TextEditor(text: $topic)
                        .font(.body)
                        .scrollContentBackground(.hidden)
                        .scrollIndicators(.never)
                        .padding(4)
                        .frame(height: 60)
                        .focused($topicFocused)
                        .disabled(phase == .generating)
                }
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5))
                )
            } header: {
                Text("Topic")
            } footer: {
                leadingFooter("The Assistant drafts the Markdown; nothing is saved until you create it.")
            }

            Section {
                WebURLListEditor(urls: $webURLs,
                                 isDisabled: phase == .generating)

                Toggle(webSearchToggleLabel, isOn: $webSearchEnabled)
                    .disabled(phase == .generating
                              || !webStore.hasSavedKey(for: webStore.searchProvider))
                    .help("Pages are fetched only when you add a link or turn on search.")

                if let webStatusMessage {
                    Text(webStatusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Web")
            }

            Section("Options") {
                Picker("Folder", selection: $folder) {
                    Text("No Folder")
                        .tag(URL?.none)

                    ForEach(store.folders()) { folder in
                        Text(folder.name)
                            .tag(Optional(folder.url))
                    }
                }
                .disabled(phase == .generating)

                Picker("Length", selection: $length) {
                    ForEach(NoteLength.allCases) { length in
                        Text(length.displayName)
                            .tag(length)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(phase == .generating)
            }
        }
        .formStyle(.grouped)
        .scrollIndicators(.never)
        .frame(height: 300)
    }

    /// A Form footer is laid out against the trailing edge when it is only a
    /// Text. The HStack and leading frame keep it on the leading edge.
    private func leadingFooter(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(text)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var webSearchToggleLabel: String {
        if webStore.hasSavedKey(for: webStore.searchProvider) {
            return "Search the web with \(webStore.searchProvider.displayName)"
        }
        return "Search the web (add a \(webStore.searchProvider.displayName) key in Settings)"
    }

    // MARK: - Draft

    private var draft: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Draft")
                    .font(.headline)

                Spacer()

                if canPreview {
                    Button {
                        showsPreview.toggle()
                    } label: {
                        Label(showsPreview ? "Edit" : "Preview",
                              systemImage: showsPreview ? "pencil" : "eye")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(showsPreview
                          ? "Edit the draft"
                          : "Preview the rendered Markdown")
                }

                if phase == .generating {
                    ProgressView()
                        .controlSize(.small)
                    Text("Writing…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            if phase == .generating {
                streamingPreview
            } else if showsPreview && canPreview {
                draftPreview
            } else if phase == .idle && title.isEmpty && bodyText.isEmpty {
                emptyDraft
            } else {
                editableDraft
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var emptyDraft: some View {
        HStack(spacing: 12) {
            EmptyStateBadge(systemImage: "sparkles")

            VStack(alignment: .leading, spacing: 2) {
                Text("The generated note will appear here.")
                    .font(.callout)
                Text("Choose a topic and length, then Generate.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
    }

    private var streamingPreview: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.isEmpty ? "Drafting…" : title)
                .font(.headline)
                .lineLimit(2)

            ScrollView {
                Text(bodyText.isEmpty ? "Starting…" : bodyText)
                    .font(bodyFont)
                    .textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 120)
            .padding(8)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5))
            )
        }
    }

    private var editableDraft: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Title")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextField("Title", text: $title)
                .textFieldStyle(.roundedBorder)

            Text("Body")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 2)

            TextEditor(text: $bodyText)
                .font(bodyFont)
                .scrollContentBackground(.hidden)
                .environment(\.layoutDirection, .leftToRight)
                .padding(8)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5))
                )
                .frame(height: 120)
        }
    }

    private var draftPreview: some View {
        MarkdownPreviewTextView(source: previewSource,
                                baseFont: previewBaseFont,
                                linkColor: linkColor,
                                maxContentWidth: nil,
                                styleKey: themeStore.accent.rawValue,
                                controller: previewController)
            .frame(height: 120)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5))
            )
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 12) {
            if let errorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let statusMessage {
                Text(statusMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 12)

            Button("Cancel") {
                cancel()
            }
            .keyboardShortcut(.cancelAction)

            switch phase {
            case .generating:
                Button("Stop") {
                    stop()
                }

            case .idle, .failed:
                Button(phase == .failed ? "Try Again" : "Generate") {
                    generate()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canGenerate)
                .keyboardShortcut(.return, modifiers: .command)

            case .ready:
                Button("Regenerate") {
                    generate()
                }
                .disabled(!canGenerate)

                Button("Create Note") {
                    create()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canCreate)
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Actions

    private func generate() {
        guard canGenerate, let provider else { return }

        generationTask?.cancel()
        phase = .generating
        showsPreview = false
        errorMessage = nil
        statusMessage = nil
        webStatusMessage = nil
        title = ""
        bodyText = ""

        let prompt = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = providers.apiKey(for: provider)

        if provider.requiresKey,
           (apiKey ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            phase = .idle
            errorMessage = "The saved API key couldn't be read. Update it in Assistant Settings."
            return
        }

        let parsedWeb = WebURLInput.parse(webURLs)
        let canSearch = webSearchEnabled && webStore.hasSavedKey(for: webStore.searchProvider)
        let searchProvider = canSearch ? webStore.searchProvider : nil
        let searchKey = searchProvider.flatMap { webStore.apiKey(for: $0) }
        let searchQuery = canSearch ? prompt : nil

        let client = AssistantCompletionClient()
        generationTask = Task { @MainActor in
            var raw = ""
            do {
                var web = WebContext()
                if !parsedWeb.urls.isEmpty || searchQuery != nil {
                    webStatusMessage = "Fetching web sources…"
                    web = await WebContextBuilder().build(urls: parsedWeb.urls,
                                                          searchQuery: searchQuery,
                                                          searchProvider: searchProvider,
                                                          searchKey: searchKey)
                    try Task.checkCancellation()
                }
                webStatusMessage = webStatus(web, inputWarnings: parsedWeb.warnings)

                let system = AssistantInstructions.generateNote(length: length, web: web)
                for try await delta in client.stream(for: provider,
                                                     apiKey: apiKey,
                                                     system: system,
                                                     user: prompt) {
                    try Task.checkCancellation()
                    raw += delta
                    apply(raw, fallbackTitle: prompt)
                }

                let result = GeneratedNote.parse(raw, fallbackTitle: prompt)
                guard result.isComplete else {
                    throw AssistantProviderError.emptyResponse
                }
                apply(raw, fallbackTitle: prompt)
                phase = .ready
            } catch is CancellationError {
                apply(raw, fallbackTitle: prompt)
                phase = raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .idle : .ready
                statusMessage = "Stopped."
            } catch {
                errorMessage = error.localizedDescription
                phase = .failed
            }
        }
    }

    private func webStatus(_ web: WebContext, inputWarnings: [String]) -> String? {
        var parts: [String] = []
        if !web.isEmpty {
            parts.append(web.summary)
        }
        parts.append(contentsOf: inputWarnings)
        parts.append(contentsOf: web.warnings)
        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }

    private func apply(_ raw: String, fallbackTitle: String) {
        let parsed = GeneratedNote.parse(raw, fallbackTitle: fallbackTitle)
        title = parsed.title
        bodyText = parsed.body
    }

    private func stop() {
        generationTask?.cancel()
        generationTask = nil
    }

    private func cancel() {
        generationTask?.cancel()
        generationTask = nil
        dismiss()
    }

    private func create() {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBody = bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, !cleanBody.isEmpty else { return }

        store.createNote(title: cleanTitle, markdown: cleanBody, in: folder)
        dismiss()
    }

    private func openAssistantSettings() {
        UserDefaults.standard.set(SettingsTab.assistant.rawValue,
                                  forKey: SettingsTab.storageKey)
        openSettings()
    }
}
