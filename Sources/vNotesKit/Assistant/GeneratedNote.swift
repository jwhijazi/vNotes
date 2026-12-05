import Foundation

/// A generated draft split into a title and Markdown body. The title follows
/// the same convention as the app's tabs: the first meaningful line, with any
/// Markdown heading markers removed.
struct GeneratedNote: Equatable {
    var title: String
    var body: String

    var isComplete: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func parse(_ raw: String, fallbackTitle: String) -> GeneratedNote {
        let text = unwrapFence(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        let fallback = fallbackTitle.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !text.isEmpty else {
            return GeneratedNote(title: fallback, body: "")
        }

        // A note that is only a code block has no title line. Use the topic
        // rather than the fence marker as its name.
        if text.hasPrefix("```") {
            return GeneratedNote(title: fallback, body: text)
        }

        if let parsed = headingAndBody(in: text) ?? NoteTitle.titleAndBody(in: text) {
            return GeneratedNote(
                title: parsed.title,
                body: parsed.body.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }

        return GeneratedNote(title: fallback, body: text)
    }

    /// Prefer the note's heading when the model adds a preamble before it.
    /// A generated note is supposed to start with one H1; the heading is the
    /// title and anything before it is dropped.
    private static func headingAndBody(in text: String) -> (title: String, body: String)? {
        let lines = text.components(separatedBy: "\n")
        guard let index = lines.firstIndex(where: { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("#") else { return false }
            let title = String(trimmed.drop(while: { $0 == "#" }))
                .trimmingCharacters(in: .whitespaces)
            return !title.isEmpty
        }) else {
            return nil
        }

        let line = lines[index].trimmingCharacters(in: .whitespaces)
        let title = String(line.drop(while: { $0 == "#" }))
            .trimmingCharacters(in: .whitespaces)
        let body = lines.dropFirst(index + 1).joined(separator: "\n")
        return (title, body)
    }

    /// Models sometimes wrap the whole note in a fence even when told not to.
    /// Unwrap only when the fence is explicitly Markdown, or a plain fence
    /// whose contents start with an H1, so a note that is genuinely a code
    /// block is left alone.
    private static func unwrapFence(_ text: String) -> String {
        let lines = text.components(separatedBy: "\n")
        guard let first = lines.first?.trimmingCharacters(in: .whitespaces),
              first.hasPrefix("```") else {
            return text
        }

        let rest = Array(lines.dropFirst())
        let isMarkdownFence = first == "```markdown" || first == "```md"
        let hasHeading = rest.contains {
            $0.trimmingCharacters(in: .whitespaces).hasPrefix("# ")
        }
        guard isMarkdownFence || (first == "```" && hasHeading) else {
            return text
        }

        var body = rest
        if let last = body.last?.trimmingCharacters(in: .whitespaces), last == "```" {
            body.removeLast()
        }
        return body.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
