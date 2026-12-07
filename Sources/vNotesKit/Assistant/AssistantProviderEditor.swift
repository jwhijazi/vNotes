import SwiftUI

/// Add or edit one provider. A sheet rather than a settings row because the
/// fields only matter while they are being changed.
struct AssistantProviderEditor: View {
    @ObservedObject private var store: AssistantProviderStore
    private let provider: AssistantProvider?

    @Environment(\.dismiss) private var dismiss

    @State private var draft: AssistantProvider
    @State private var apiKey: String
    @State private var willRemoveKey = false
    @State private var presetID: String
    @State private var models: [String] = []
    @State private var status: ConnectionStatus = .idle
    @State private var isTesting = false
    @State private var errorMessage: String?

    init(store: AssistantProviderStore,
         provider: AssistantProvider?,
         initialStatus: ConnectionStatus = .idle) {
        _store = ObservedObject(wrappedValue: store)
        self.provider = provider

        let start = provider?.presetID.flatMap(AssistantProviderPreset.preset(for:)) ?? .ollama
        _draft = State(initialValue: provider ?? start.makeProvider())
        // Never load the secret into the editor. An empty field means "keep
        // the saved key" for an existing provider.
        _apiKey = State(initialValue: "")
        _presetID = State(initialValue: provider?.presetID ?? start.id)
        _status = State(initialValue: initialStatus)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    if isAdding {
                        Picker("Preset", selection: $presetID) {
                            ForEach(AssistantProviderPreset.all) { preset in
                                Label {
                                    Text(preset.name)
                                } icon: {
                                    ProviderLogoIcon(name: preset.logoName,
                                                     fallbackSymbol: preset.systemImage)
                                }
                                .tag(preset.id)
                            }
                        }
                        .onChange(of: presetID) { _, newValue in
                            applyPreset(newValue)
                        }
                    }

                    TextField("Name", text: $draft.name)

                    if draft.presetID == AssistantProviderPreset.custom.id {
                        Picker("Kind", selection: $draft.kind) {
                            ForEach(AssistantProviderKind.allCases, id: \.self) { kind in
                                Text(kind.displayName)
                                    .tag(kind)
                            }
                        }
                        .onChange(of: draft.kind) { _, newValue in
                            draft.requiresKey = newValue == .cloud
                        }
                    } else {
                        LabeledContent("Kind") {
                            Text(draft.kind.displayName)
                                .foregroundStyle(.secondary)
                        }
                    }

                    TextField("Base URL", text: $draft.baseURL)
                        .font(.body.monospaced())
                        .autocorrectionDisabled()
                        .environment(\.layoutDirection, .leftToRight)
                        .help("The address of the provider's API.")
                } header: {
                    Text("Provider")
                } footer: {
                    footerText("Presets fill the address for you. A custom provider works with any OpenAI-compatible endpoint.")
                }

                Section {
                    SecureField("API key", text: $apiKey)
                        .autocorrectionDisabled()
                        .environment(\.layoutDirection, .leftToRight)

                    if hasSavedKey {
                        savedKeyRow
                    }

                    LabeledContent("Model") {
                        HStack(spacing: 8) {
                            TextField("Model name", text: $draft.model)
                                .labelsHidden()
                                .font(.body.monospaced())
                                .environment(\.layoutDirection, .leftToRight)
                                .frame(width: 190)

                            Menu {
                                if models.isEmpty {
                                    Button("Test the connection to load models") {}
                                        .disabled(true)
                                } else {
                                    ForEach(models, id: \.self) { model in
                                        Button(model) {
                                            draft.model = model
                                        }
                                    }
                                }
                            } label: {
                                Text("Choose")
                                    .foregroundStyle(.secondary)
                            }
                            .help(models.isEmpty
                                  ? "Test the connection to load the model list"
                                  : "Choose from the provider's models")
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Button("Test Connection") {
                                Task { await testConnection() }
                            }
                            .disabled(isTesting || draft.normalizedBaseURL.isEmpty)

                            if isTesting {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Testing…")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Connection")
                } footer: {
                    footerText(keyFooter)
                }
            }
            .formStyle(.grouped)
            .frame(height: 430)

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                if let message = status.message {
                    Label(message, systemImage: status.systemImage)
                        .font(.callout)
                        .foregroundStyle(status.color)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack(spacing: 12) {
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.callout)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 12)

                    Button("Cancel") {
                        dismiss()
                    }
                    .keyboardShortcut(.cancelAction)

                    Button(isAdding ? "Add Provider" : "Save") {
                        save()
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
                }
            }
            .padding(16)
        }
        .frame(width: 520)
    }

    private var isAdding: Bool {
        provider == nil
    }

    private var hasSavedKey: Bool {
        guard let provider else { return false }
        return store.hasSavedKey(for: provider)
    }

    private var savedKeyRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(willRemoveKey
                     ? "The saved key will be removed when you save."
                     : "A key is saved in the Keychain.")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 8)

                Button(willRemoveKey ? "Keep Key" : "Remove Key") {
                    willRemoveKey.toggle()
                }
                .controlSize(.small)
            } else {
                Text("Saving replaces the key in the Keychain.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var canSave: Bool {
        guard !draft.trimmedName.isEmpty else { return false }
        guard AssistantProvider.isValidBaseURL(draft.normalizedBaseURL) else { return false }
        if draft.requiresKey {
            if !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return true
            }
            return hasSavedKey && !willRemoveKey
        }
        return true
    }

    private var keyFooter: String {
        if draft.kind == .local {
            return "Local providers usually don't need a key. If yours does, it is stored in the macOS Keychain."
        }
        return "The key is stored in the macOS Keychain. It is never written to your notes or preferences."
    }

    private func applyPreset(_ id: String) {
        guard isAdding, let preset = AssistantProviderPreset.preset(for: id) else { return }
        draft.name = preset.name
        draft.kind = preset.kind
        draft.wireFormat = preset.wireFormat
        draft.baseURL = preset.baseURL
        draft.requiresKey = preset.requiresKey
        draft.model = preset.defaultModel
        draft.presetID = preset.id
        models = []
        status = .idle
        errorMessage = nil
    }

    private func testConnection() async {
        errorMessage = nil
        status = .idle
        isTesting = true
        defer { isTesting = false }

        var key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.isEmpty, hasSavedKey {
            let saved = store.apiKey(for: draft) ?? ""
            if saved.isEmpty {
                status = .failure("The saved key couldn't be read. Enter it again or allow Keychain access.")
                return
            }
            key = saved
        }
        if draft.requiresKey && key.isEmpty {
            status = .failure("Add an API key first.")
            return
        }

        do {
            let fetched = try await AssistantProviderClient()
                .fetchModels(for: draft, apiKey: key.isEmpty ? nil : key)
            models = fetched
            if draft.model.isEmpty, let first = fetched.first {
                draft.model = first
            }
            if fetched.isEmpty {
                status = .success("Connected. Enter a model name.")
            } else {
                let count = fetched.count
                status = .success("Connected · \(count) model\(count == 1 ? "" : "s")")
            }
        } catch {
            status = .failure(error.localizedDescription)
        }
    }

    private func save() {
        errorMessage = nil
        do {
            let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            try store.save(draft, apiKey: key)
            if key.isEmpty && willRemoveKey {
                store.removeAPIKey(for: draft)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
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

enum ConnectionStatus: Equatable {
    case idle
    case success(String)
    case failure(String)
    var message: String? {
        switch self {
        case .idle:
            return nil
        case .success(let message), .failure(let message):
            return message
        }
    }

    var systemImage: String {
        switch self {
        case .idle:
            return "circle"
        case .success:
            return "checkmark.circle"
        case .failure:
            return "exclamationmark.triangle"
        }
    }

    var color: Color {
        switch self {
        case .failure:
            return Color(nsColor: .systemRed)
        case .success:
            return Color(nsColor: .systemGreen)
        case .idle:
            return .secondary
        }
    }
}
