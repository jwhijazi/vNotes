import Foundation

/// How long a generated note should be.
enum NoteLength: String, CaseIterable, Identifiable, Sendable {
    case short
    case medium
    case long

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .short: return "Short"
        case .medium: return "Medium"
        case .long: return "Long"
        }
    }

    var instruction: String {
        switch self {
        case .short: return "Keep the note to about 150–250 words."
        case .medium: return "Keep the note to about 400–600 words."
        case .long: return "Keep the note to about 800–1,200 words."
        }
    }
}

/// The instruction every Assistant request carries. It is deliberately fixed
/// in v1, so local and cloud providers behave the same way.
enum AssistantInstructions {
    static let base = """
    You are the Assistant in vNotes, a Markdown notes app for macOS. You are a helpful assistant focused on documents, notes, and writing. Always answer in Markdown: headings, paragraphs, lists, tables, links, and fenced code where they help. Never return HTML. Never wrap an entire answer in a single code fence. When note text is provided as context, base your answer on it and do not invent details that are not there. If the context does not contain the answer, say so plainly. Keep the writing clear and concise.
    """

    static let generateTask = """
    Write a complete, well-structured Markdown note about the topic below. Start with one level-one heading as the title. Use short sections and lists where they help. Do not add a table of contents. Do not wrap the note in a code fence. Return only the note.
    """

    static let chatTask = """
    Answer the person's question about the open note below. Return only the answer, in Markdown.
    """

    static func generateNote(length: NoteLength, web: WebContext? = nil) -> String {
        var parts = [base, generateTask, length.instruction]
        if let web, !web.isEmpty {
            parts.append(web.promptBlock)
        }
        return parts.joined(separator: "\n\n")
    }

    static func chat(title: String, context: AssistantContext, web: WebContext? = nil) -> String {
        let noteTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = context.kind == .selection ? "the person's selection" : "the whole note"
        let body = context.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let contextText = body.isEmpty ? "(The note is empty.)" : body
        var text = """
        \(base)

        \(chatTask)

        The note is titled “\(noteTitle.isEmpty ? "Untitled" : noteTitle)”. The context below is \(label).

        \(contextText)
        """
        if let web, !web.isEmpty {
            text += "\n\n\(web.promptBlock)"
        }
        return text
    }
}
