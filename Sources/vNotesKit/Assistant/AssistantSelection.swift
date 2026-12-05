import Foundation

/// A command from the editor's selection context menu.
enum AssistantSelectionAction: String, Sendable {
    case ask
    case explain
    case summarize
    case improve
}

struct AssistantSelectionRequest: Identifiable, Equatable, Sendable {
    let id: UUID
    let action: AssistantSelectionAction

    init(action: AssistantSelectionAction) {
        self.id = UUID()
        self.action = action
    }
}
