import SwiftUI

/// One request to show the New Note from Web Page sheet.
struct WebNoteRequest: Identifiable {
    let id = UUID()
}

enum WebNotePhase: Equatable {
    case idle
    case working
    case failed
}

/// The URL import sheet: one address, an optional Assistant pass, and one
/// Create Note. Nothing reaches the library until the import finishes.
struct WebNoteSheet: View {
    @ObservedObject private var store: NoteStore
    @ObservedObject private var providers: AssistantProviderStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings

    @State private var address = ""
    @State private var useAssistant = false
    @State private var phase: WebNotePhase = .idle
    @State private var statusMessage = ""
    @State private var errorMessage: String?
    @State private var importTask: Task<Void, Never>?
    @FocusState private var addressFocused: Bool

    init(store: NoteStore, providers: AssistantProviderStore = .shared) {
        _store = ObservedObject(wrappedValue: store)
        _providers = ObservedObject(wrappedValue: providers)
    }

    private var url: URL? {
        WebURL.parseUserInput(address)
    }

    private var addressProblem: String? {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if url == nil {
            if trimmed.lowercased().hasPrefix("http://") {
                return "Use an HTTPS link."
            }
            return "That web address isn't valid."
        }
        return nil
    }

    private var isWorking: Bool {
        phase == .working
    }

    private var canCreate: Bool {
        url != nil && addressProblem == nil && !isWorking
    }

    private var provider: AssistantProvider? {
        providers.defaultProvider
    }

    private var providerProblem: String? {
        guard let provider else {
            return "Add a provider to read pages with the Assistant."
        }
        if provider.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Choose a model in Assistant Settings."
        }
        if provider.requiresKey && !providers.hasSavedKey(for: provider) {
            return "Add an API key in Assistant Settings."
        }
        return nil
    }

    private var assistantAvailable: Bool {
        providerProblem == nil
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            form
            Divider()
            footer
        }
        .frame(width: 520)
        .onAppear { addressFocused = true }
        .onDisappear { importTask?.cancel() }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "globe")
                .font(.title2)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 2) {
                Text("New Note from Web Page")
                    .font(.headline)
                Text("The page becomes a Markdown note. Its links and pictures are kept.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    // MARK: - Form

    private var form: some View {
        Form {
            Section {
                TextField("Web Address", text: $address,
                          prompt: Text("https://example.com/article"))
                    .focused($addressFocused)
                    .disabled(isWorking)
                    .onSubmit { create() }

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(Color(nsColor: .systemRed))
                } else if let addressProblem {
                    Text(addressProblem)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Toggle("Read only the important parts", isOn: $useAssistant)
                    .disabled(isWorking || !assistantAvailable)

                assistantCaption
            }
        }
        .formStyle(.grouped)
        .disabled(isWorking)
    }

    @ViewBuilder
    private var assistantCaption: some View {
        if let provider, assistantAvailable {
            let destination = provider.kind == .cloud ? "the provider" : "this Mac"
            Text("Uses \(provider.name) · \(provider.model). Sends the page text to \(destination).")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            HStack(spacing: 8) {
                Text(providerProblem ?? "Add a provider to read pages with the Assistant.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Open Assistant Settings") { openAssistantSettings() }
                    .controlSize(.small)
                    .disabled(isWorking)
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 12) {
            if isWorking {
                ProgressView()
                    .controlSize(.small)
                Text(statusMessage.isEmpty ? "Working…" : statusMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Button("Cancel") { cancel() }
                .keyboardShortcut(.cancelAction)

            Button("Create Note") { create() }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!canCreate)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    // MARK: - Work

    private func create() {
        guard let url, canCreate else { return }
        errorMessage = nil
        phase = .working
        statusMessage = "Loading the page…"

        let wantsAssistant = useAssistant && assistantAvailable
        let provider = wantsAssistant ? provider : nil
        let apiKey = provider.flatMap { providers.apiKey(for: $0) }
        let folder = store.selectedFolder
        let importer = WebNoteImporter()

        importTask = Task {
            do {
                let page = try await importer.fetchPage(from: url)
                try Task.checkCancellation()

                var markdown = page.markdown
                var usedPageText = false
                if let provider {
                    statusMessage = "Reading the page with \(provider.name)…"
                    do {
                        markdown = try await WebNoteSummary.summarize(
                            title: page.title,
                            url: page.finalURL,
                            markdown: page.markdown,
                            provider: provider,
                            apiKey: apiKey
                        )
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        usedPageText = true
                    }
                }
                try Task.checkCancellation()

                statusMessage = "Saving pictures…"
                let images = await importer.downloadImages(referencedIn: markdown,
                                                           from: page) { index, total in
                    statusMessage = "Saving picture \(index) of \(total)…"
                }
                try Task.checkCancellation()

                let document = store.createWebNote(title: page.title,
                                                   sourceTitle: page.title,
                                                   markdown: markdown,
                                                   source: page.finalURL,
                                                   images: images,
                                                   in: folder)
                guard document != nil else {
                    throw WebFetchError.emptyPage
                }
                if usedPageText {
                    store.statusMessage = "Created “\(page.title)” · kept the page's own text"
                }
                dismiss()
            } catch is CancellationError {
                phase = .idle
                statusMessage = ""
            } catch {
                phase = .failed
                statusMessage = ""
                errorMessage = error.localizedDescription
            }
        }
    }

    private func cancel() {
        importTask?.cancel()
        importTask = nil
        dismiss()
    }

    private func openAssistantSettings() {
        UserDefaults.standard.set(SettingsTab.assistant.rawValue,
                                  forKey: SettingsTab.storageKey)
        openSettings()
    }
}
