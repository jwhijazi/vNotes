import AppKit
import SwiftUI

enum AssistantContextMode: Hashable {
    case selection
    case wholeNote
}

/// The right-side Assistant panel. It replaces the inspector while it is open
/// and keeps one in-memory conversation per note.
struct AssistantPanelView: View {
    @ObservedObject private var store: NoteStore
    @ObservedObject private var chat: AssistantChatStore
    @ObservedObject private var providers: AssistantProviderStore
    @ObservedObject private var prefs = Preferences.shared
    @ObservedObject private var themeStore = ThemeStore.shared

    @Environment(\.openSettings) private var openSettings

    @State private var prompt = ""
    @State private var contextMode: AssistantContextMode = .selection
    @State private var previewController = EditorController()
    @State private var actionMessage: String?
    @State private var actionMessageTask: Task<Void, Never>?
    @State private var handledSelectionRequestID: UUID?
    @FocusState private var composerFocused: Bool

    init(store: NoteStore, providers: AssistantProviderStore = .shared) {
        _store = ObservedObject(wrappedValue: store)
        _chat = ObservedObject(wrappedValue: store.assistant)
        _providers = ObservedObject(wrappedValue: providers)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            if document != nil {
                contextSection
                Divider()
            }

            conversation

            if let answer = latestAnswer {
                Divider()
                answerActions(answer)
            }

            Divider()
            composer
        }
        .onAppear {
            handleSelectionRequest(store.editor.assistantSelectionRequest)
            if canType {
                composerFocused = true
            }
        }
        .onChange(of: store.editor.assistantSelectionRequest) { _, request in
            handleSelectionRequest(request)
        }
        .onChange(of: store.selectedDocument?.id) { oldID, newID in
            if let oldID, oldID != newID {
                // NoteStore also stops the stream; this keeps the panel's
                // status text right when the view is open.
                chat.stop(oldID, status: "Stopped when you switched notes.")
            }
            prompt = ""
            contextMode = .selection
            actionMessage = nil
            actionMessageTask?.cancel()
        }
        .onDisappear {
            actionMessageTask?.cancel()
        }
    }

    private var document: NoteDocument? {
        store.selectedDocument
    }

    private var documentID: UUID? {
        document?.id
    }

    private var messages: [AssistantChatMessage] {
        guard let documentID else { return [] }
        return chat.messages(for: documentID)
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

    private var context: AssistantContext {
        AssistantContext.make(
            selection: effectiveContextMode == .selection ? store.editor.selectedText : nil,
            note: document?.content ?? ""
        )
    }

    /// The picker and the chip agree: with no selection the effective context
    /// is the whole note, even if Selection was chosen earlier.
    private var effectiveContextMode: AssistantContextMode {
        let hasSelection = !store.editor.selectedText
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return hasSelection ? contextMode : .wholeNote
    }

    private var contextModeBinding: Binding<AssistantContextMode> {
        Binding(
            get: { effectiveContextMode },
            set: { contextMode = $0 }
        )
    }

    private var canType: Bool {
        document != nil && providerProblem == nil
    }

    private var isStreaming: Bool {
        guard let documentID else { return false }
        return chat.isStreaming(documentID)
    }

    private var canSend: Bool {
        canType
            && !isStreaming
            && !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var latestAnswer: String? {
        guard !isStreaming,
              let last = messages.last,
              last.role == .assistant else {
            return nil
        }
        let text = last.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private var canEditNote: Bool {
        document != nil && !store.isPreviewEnabled && store.editor.canEdit
    }

    private var canReplaceSelection: Bool {
        canEditNote
            && !store.editor.selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var currentError: String? {
        guard let documentID else { return nil }
        return chat.error(for: documentID)
    }

    private var currentStatus: String? {
        guard let documentID else { return nil }
        return chat.status(for: documentID)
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

    private var conversationSource: String {
        messages.map { message in
            let label = message.role == .user ? "**You**" : "**Assistant**"
            let text = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return "\(label)\n\n\(text.isEmpty ? "…" : text)"
        }
        .joined(separator: "\n\n---\n\n")
    }

    private var composerPlaceholder: String {
        if document == nil {
            return "Open a note to ask about it."
        }
        if providerProblem != nil {
            return "Set up the Assistant in Settings."
        }
        return "Ask about this note…"
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let provider {
                    ProviderMark(provider: provider)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Assistant")
                            .font(.headline)

                        Text(provider.model.isEmpty
                             ? provider.name
                             : "\(provider.name) · \(provider.model)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer(minLength: 6)

                    Text(provider.kind.displayName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Image(systemName: "sparkles")
                        .foregroundStyle(.secondary)
                    Text("Assistant")
                        .font(.headline)
                    Spacer()
                }

                Button {
                    newChat()
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .buttonStyle(.borderless)
                .help("Start a new chat")
                .accessibilityLabel("New chat")
                .disabled(document == nil || (messages.isEmpty && prompt.isEmpty))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Context

    private var contextSection: some View {
        VStack(alignment: .center, spacing: 8) {
            Text(document?.displayTitle ?? "")
                .font(.caption.weight(.medium))
                .lineLimit(1)

            Picker("Context", selection: contextModeBinding) {
                Text("Selection")
                    .tag(AssistantContextMode.selection)
                Text("Whole Note")
                    .tag(AssistantContextMode.wholeNote)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 210)

            Text(context.chip)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    // MARK: - Conversation

    @ViewBuilder
    private var conversation: some View {
        if document == nil {
            emptyState(
                title: "Open a note to ask about it",
                message: "The Assistant answers questions about the note in the editor."
            )
        } else if let providerProblem {
            emptyState(
                title: providerProblem,
                message: "The Assistant uses the default provider from Settings.",
                actionTitle: "Open Assistant Settings",
                action: openAssistantSettings
            )
        } else if messages.isEmpty {
            emptyState(
                title: "Ask about this note",
                message: "Choose a selection or the whole note, then ask a question."
            )
        } else {
            MarkdownPreviewTextView(source: conversationSource,
                                    baseFont: previewBaseFont,
                                    linkColor: linkColor,
                                    maxContentWidth: nil,
                                    styleKey: themeStore.accent.rawValue,
                                    controller: previewController,
                                    sticksToBottom: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func emptyState(title: String,
                            message: String,
                            actionTitle: String? = nil,
                            action: (() -> Void)? = nil) -> some View {
        VStack(spacing: 10) {
            EmptyStateBadge(systemImage: "sparkles")

            Text(title)
                .font(.callout.weight(.medium))
                .multilineTextAlignment(.center)

            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .controlSize(.small)
                    .padding(.top, 2)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func answerActions(_ answer: String) -> some View {
        HStack(spacing: 6) {
            Button("Copy") {
                copyAnswer(answer)
            }
            .help("Copy this answer")

            Button("Insert") {
                insertAnswer(answer)
            }
            .help("Insert this answer at the caret")
            .disabled(!canEditNote)

            Button("Replace") {
                replaceAnswer(answer)
            }
            .help("Replace the selection with this answer")
            .disabled(!canReplaceSelection)

            Spacer(minLength: 4)

            Button("Create Note") {
                createNote(from: answer)
            }
            .help("Create a note from this answer")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    // MARK: - Composer

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("", text: $prompt, prompt: Text(composerPlaceholder), axis: .vertical)
                .textFieldStyle(.plain)
                .font(bodyFont)
                .lineLimit(1...5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .focused($composerFocused)
                .disabled(!canType)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5))
                )

            HStack(spacing: 8) {
                if isStreaming {
                    ProgressView()
                        .controlSize(.small)
                    Text("Answering…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if let currentError {
                    Text(currentError)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                } else if let actionMessage {
                    Text(actionMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                } else if let currentStatus {
                    Text(currentStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                if isStreaming {
                    Button("Stop") {
                        if let documentID {
                            chat.stop(documentID)
                        }
                    }
                } else {
                    Button("Send") {
                        send()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSend)
                    .keyboardShortcut(.return, modifiers: .command)
                }
            }
        }
        .padding(16)
    }

    // MARK: - Actions

    private func send() {
        guard let documentID, canSend else { return }
        let title = document?.displayTitle ?? "Untitled"

        actionMessage = nil
        actionMessageTask?.cancel()

        if chat.send(documentID: documentID,
                     title: title,
                     context: context,
                     prompt: prompt) {
            prompt = ""
            composerFocused = true
        }
    }

    private func newChat() {
        guard let documentID else { return }
        chat.clear(documentID)
        prompt = ""
        actionMessage = nil
        actionMessageTask?.cancel()
        composerFocused = canType
    }

    private func handleSelectionRequest(_ request: AssistantSelectionRequest?) {
        guard let request, request.id != handledSelectionRequestID else { return }
        handledSelectionRequestID = request.id
        store.editor.assistantSelectionRequest = nil
        contextMode = .selection
        actionMessage = nil
        actionMessageTask?.cancel()

        switch request.action {
        case .ask:
            prompt = ""
            composerFocused = true
        case .explain:
            sendPreset("Explain this selection in plain language.")
        case .summarize:
            sendPreset("Summarize this selection in a few sentences.")
        case .improve:
            sendPreset("Improve the writing of this selection. Return only the improved text in Markdown.")
        }
    }

    private func sendPreset(_ text: String) {
        prompt = text
        send()
    }

    private func copyAnswer(_ answer: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(answer, forType: .string)
        showActionMessage("Copied.")
    }

    private func insertAnswer(_ answer: String) {
        if store.editor.insertAssistantAnswer(answer) {
            showActionMessage("Inserted.")
        } else {
            showActionMessage("Couldn't insert here.")
        }
    }

    private func replaceAnswer(_ answer: String) {
        if store.editor.replaceSelection(withAssistantAnswer: answer) {
            showActionMessage("Replaced.")
        } else {
            showActionMessage("Select some text first.")
        }
    }

    private func createNote(from answer: String) {
        let noteTitle = document?.displayTitle ?? "Assistant Answer"
        let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstLine = text.components(separatedBy: "\n").first?
            .trimmingCharacters(in: .whitespaces) ?? ""

        let draft: GeneratedNote
        if firstLine.hasPrefix("# ") {
            draft = GeneratedNote.parse(text, fallbackTitle: noteTitle)
        } else {
            draft = GeneratedNote(title: "\(noteTitle) — Assistant", body: text)
        }
        store.assistantNoteRequest = AssistantNoteRequest(draft: draft)
    }

    private func showActionMessage(_ message: String) {
        actionMessage = message
        actionMessageTask?.cancel()
        actionMessageTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            actionMessage = nil
        }
    }

    private func openAssistantSettings() {
        UserDefaults.standard.set(SettingsTab.assistant.rawValue,
                                  forKey: SettingsTab.storageKey)
        openSettings()
    }
}
