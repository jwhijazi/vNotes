import Foundation

enum AssistantChatRole: String, Sendable {
    case user
    case assistant
}

struct AssistantChatMessage: Identifiable, Equatable, Sendable {
    let id: UUID
    let role: AssistantChatRole
    var text: String

    init(id: UUID = UUID(), role: AssistantChatRole, text: String) {
        self.id = id
        self.role = role
        self.text = text
    }
}

/// The in-memory conversation for each open note in one window. Nothing is
/// persisted to disk in v1.
@MainActor
final class AssistantChatStore: ObservableObject {
    @Published private(set) var messagesByDocument: [UUID: [AssistantChatMessage]] = [:]
    @Published private(set) var streamingDocumentID: UUID?
    @Published private(set) var errorsByDocument: [UUID: String] = [:]
    @Published private(set) var statusesByDocument: [UUID: String] = [:]

    private let providers: AssistantProviderStore
    private let client: AssistantCompletionClient
    private var task: Task<Void, Never>?
    private var stopStatusByDocument: [UUID: String] = [:]

    init(providers: AssistantProviderStore = .shared,
         client: AssistantCompletionClient = AssistantCompletionClient()) {
        self.providers = providers
        self.client = client
    }

    func messages(for documentID: UUID) -> [AssistantChatMessage] {
        messagesByDocument[documentID] ?? []
    }

    func isStreaming(_ documentID: UUID) -> Bool {
        streamingDocumentID == documentID
    }

    func error(for documentID: UUID) -> String? {
        errorsByDocument[documentID]
    }

    func status(for documentID: UUID) -> String? {
        statusesByDocument[documentID]
    }

    @discardableResult
    func send(documentID: UUID,
              title: String,
              context: AssistantContext,
              prompt: String,
              web: WebContext? = nil) -> Bool {
        let cleanPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPrompt.isEmpty else { return false }
        guard task == nil else { return false }

        guard let provider = providers.defaultProvider else {
            errorsByDocument[documentID] = "Add a provider to start."
            return false
        }
        guard !provider.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorsByDocument[documentID] = "Choose a model in Assistant Settings."
            return false
        }

        let key = providers.apiKey(for: provider)
        if provider.requiresKey,
           (key ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorsByDocument[documentID] = "Add an API key in Assistant Settings."
            return false
        }

        let userMessage = AssistantChatMessage(role: .user, text: cleanPrompt)
        let assistantMessage = AssistantChatMessage(role: .assistant, text: "")
        var messages = messagesByDocument[documentID] ?? []
        messages.append(userMessage)
        messages.append(assistantMessage)
        messagesByDocument[documentID] = messages
        errorsByDocument[documentID] = nil
        statusesByDocument[documentID] = nil
        streamingDocumentID = documentID

        let history = messages
            .filter { $0.id != assistantMessage.id }
            .map { AssistantChatTurn(role: $0.role == .user ? .user : .assistant,
                                     content: $0.text) }
        let system = AssistantInstructions.chat(title: title, context: context, web: web)
        let assistantID = assistantMessage.id

        task = Task { @MainActor [weak self] in
            guard let self else { return }

            do {
                for try await delta in self.client.stream(for: provider,
                                                          apiKey: key,
                                                          system: system,
                                                          messages: history) {
                    try Task.checkCancellation()
                    self.append(delta, to: assistantID, documentID: documentID)
                }

                if self.text(of: assistantID, documentID: documentID)
                    .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.remove(assistantID, documentID: documentID)
                    self.errorsByDocument[documentID] = AssistantProviderError.emptyResponse.localizedDescription
                }
                if let status = self.stopStatusByDocument[documentID] {
                    self.statusesByDocument[documentID] = status
                }
                self.finish(documentID)
            } catch is CancellationError {
                self.finishCancelled(documentID: documentID, assistantID: assistantID)
            } catch {
                let text = self.text(of: assistantID, documentID: documentID)
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.remove(assistantID, documentID: documentID)
                }
                self.errorsByDocument[documentID] = error.localizedDescription
                self.finish(documentID)
            }
        }
        return true
    }

    /// Stops the stream for one note. The partial answer stays.
    func stop(_ documentID: UUID, status: String = "Stopped.") {
        guard streamingDocumentID == documentID else { return }
        stopStatusByDocument[documentID] = status
        task?.cancel()
    }

    func clear(_ documentID: UUID) {
        if streamingDocumentID == documentID {
            stop(documentID)
        }
        messagesByDocument[documentID] = nil
        errorsByDocument[documentID] = nil
        statusesByDocument[documentID] = nil
        stopStatusByDocument[documentID] = nil
    }

    func cancelAll() {
        if let documentID = streamingDocumentID {
            stop(documentID)
        }
    }

    /// Used by snapshot tests to show a finished conversation.
    func setMessages(_ messages: [AssistantChatMessage], for documentID: UUID) {
        messagesByDocument[documentID] = messages
    }

    private func append(_ delta: String, to id: UUID, documentID: UUID) {
        guard !delta.isEmpty else { return }
        var messages = messagesByDocument[documentID] ?? []
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index].text += delta
        messagesByDocument[documentID] = messages
    }

    private func text(of id: UUID, documentID: UUID) -> String {
        messagesByDocument[documentID]?.first { $0.id == id }?.text ?? ""
    }

    private func remove(_ id: UUID, documentID: UUID) {
        var messages = messagesByDocument[documentID] ?? []
        messages.removeAll { $0.id == id }
        messagesByDocument[documentID] = messages
    }

    private func finish(_ documentID: UUID) {
        if streamingDocumentID == documentID {
            streamingDocumentID = nil
        }
        task = nil
        stopStatusByDocument[documentID] = nil
    }

    private func finishCancelled(documentID: UUID, assistantID: UUID) {
        guard messagesByDocument[documentID]?.contains(where: { $0.id == assistantID }) == true else {
            finish(documentID)
            return
        }

        if text(of: assistantID, documentID: documentID)
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            remove(assistantID, documentID: documentID)
        }
        statusesByDocument[documentID] = stopStatusByDocument.removeValue(forKey: documentID) ?? "Stopped."
        finish(documentID)
    }
}
