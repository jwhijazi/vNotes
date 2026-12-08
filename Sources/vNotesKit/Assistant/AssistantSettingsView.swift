import SwiftUI

/// Settings > Assistant. Providers are added, edited, and removed here; the
/// assistant panel itself is a later step.
struct AssistantSettingsView: View {
    @ObservedObject private var store: AssistantProviderStore
    @ObservedObject private var webStore: WebAccessStore
    @State private var editorRequest: EditorRequest?
    @State private var providerToRemove: AssistantProvider?
    @State private var webKeyDraft = ""
    @State private var webKeyError: String?

    init(store: AssistantProviderStore = .shared,
         webStore: WebAccessStore = .shared) {
        _store = ObservedObject(wrappedValue: store)
        _webStore = ObservedObject(wrappedValue: webStore)
    }

    var body: some View {
        Form {
            providersSection
            webSearchSection
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sheet(item: $editorRequest) { request in
            AssistantProviderEditor(store: store, provider: request.provider)
        }
        .confirmationDialog(
            "Remove \(providerToRemove?.name ?? "Provider")?",
            isPresented: removalBinding
        ) {
            Button("Remove Provider", role: .destructive) {
                if let providerToRemove {
                    store.remove(providerToRemove)
                }
                providerToRemove = nil
            }
            Button("Cancel", role: .cancel) {
                providerToRemove = nil
            }
        } message: {
            Text("The Assistant will stop using this provider. Any saved API key is deleted from the Keychain.")
        }
    }

    private var providersSection: some View {
        Section {
            if store.providers.isEmpty {
                emptyState
            } else {
                ForEach(store.providers) { provider in
                    providerRow(provider)
                }

                SettingsActionButton(title: "Add Provider…", systemImage: "plus") {
                    editorRequest = .add
                }

                Picker("Default provider", selection: defaultProviderBinding) {
                    ForEach(store.providers) { provider in
                        Text("\(provider.name) · \(provider.kind.displayName)")
                            .tag(provider.id as UUID?)
                    }
                }
            }
        } header: {
            Text("Providers")
        } footer: {
            footerText("API keys are stored in the macOS Keychain. Local providers keep note text on this Mac; cloud providers receive only what you ask about. New requests use the default provider, and each provider keeps its own model.")
        }
    }

    private var webSearchSection: some View {
        Section {
            Picker("Search provider", selection: $webStore.searchProvider) {
                ForEach(WebSearchProvider.allCases) { provider in
                    Label {
                        Text(provider.displayName)
                    } icon: {
                        WebSearchProviderLogo(provider: provider, size: 16)
                    }
                    .tag(provider)
                }
            }
            .onChange(of: webStore.searchProvider) { _, _ in
                webKeyDraft = ""
                webKeyError = nil
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("API key")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    SecureField("", text: $webKeyDraft)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .environment(\.layoutDirection, .leftToRight)

                    SettingsActionButton(title: "Save", systemImage: "checkmark") {
                        saveWebKey()
                    }
                    .disabled(webKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if webStore.hasSavedKey(for: webStore.searchProvider) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("A key is saved in the Keychain.")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 8)

                    SettingsActionButton(title: "Remove Key",
                                         systemImage: "trash",
                                         isDestructive: true) {
                        webStore.removeKey(for: webStore.searchProvider)
                    }
                }
            }

            if let signup = webStore.searchProvider.signupURL {
                Link(destination: signup) {
                    Label("Get a \(webStore.searchProvider.displayName) API key",
                          systemImage: "key")
                }
                .controlSize(.small)
            }

            if let webKeyError {
                Text(webKeyError)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text("Web Search")
        } footer: {
            footerText("Used by the New Note sheet when web search is on. Keys are stored in the macOS Keychain. A page is fetched only when you add its link or turn on search.")
        }
    }

    private func saveWebKey() {
        webKeyError = nil
        do {
            try webStore.saveKey(webKeyDraft, for: webStore.searchProvider)
            webKeyDraft = ""
        } catch {
            webKeyError = error.localizedDescription
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            EmptyStateBadge(systemImage: "sparkles")

            Text("Add a provider to use the Assistant")
                .font(.headline)

            Text("Use a model on this Mac, or connect a cloud account with your own key.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                editorRequest = .add
            } label: {
                Label("Add Provider…", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }

    private func providerRow(_ provider: AssistantProvider) -> some View {
        HStack(spacing: 10) {
            ProviderMark(provider: provider)

            VStack(alignment: .leading, spacing: 2) {
                Text(provider.name)
                    .lineLimit(1)

                Text(provider.model.isEmpty ? provider.host : provider.model)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)

            Text(provider.kind.displayName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Menu {
                Button("Edit…") {
                    editorRequest = .edit(provider)
                }

                Divider()

                Button("Remove…", role: .destructive) {
                    providerToRemove = provider
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Edit or remove \(provider.name)")
            .accessibilityLabel("Actions for \(provider.name)")
        }
        .padding(.vertical, 2)
    }

    private var defaultProviderBinding: Binding<UUID?> {
        Binding(
            get: { store.defaultProviderID },
            set: { store.setDefaultProvider($0) }
        )
    }

    private var removalBinding: Binding<Bool> {
        Binding(
            get: { providerToRemove != nil },
            set: { isPresented in
                if !isPresented {
                    providerToRemove = nil
                }
            }
        )
    }

    private func footerText(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(text)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private enum EditorRequest: Identifiable {
    case add
    case edit(AssistantProvider)

    var id: String {
        switch self {
        case .add:
            return "add"
        case .edit(let provider):
            return provider.id.uuidString
        }
    }

    var provider: AssistantProvider? {
        switch self {
        case .add:
            return nil
        case .edit(let provider):
            return provider
        }
    }
}
