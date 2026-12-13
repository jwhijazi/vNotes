import Foundation
import Combine

/// A single open note (a tab in the window).
@MainActor
public final class NoteDocument: ObservableObject, Identifiable {
    public let id: UUID
    @Published public var content: String
    @Published public var fileURL: URL?
    @Published public var isDirty: Bool = false
    @Published public var lastSavedAt: Date?
    /// Tags stored next to the file, never inside the note text.
    @Published public var tags: [String] = []

    public init(id: UUID = UUID(), content: String = "", fileURL: URL? = nil) {
        self.id = id
        self.content = content
        self.fileURL = fileURL
    }

    /// Title shown on the tab: first meaningful line, else the file name, else "Untitled".
    public var displayTitle: String {
        NoteTitle.title(in: content,
                        fallback: fileURL?.deletingPathExtension().lastPathComponent ?? "Untitled")
    }

    public var wordCount: Int {
        content.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).count
    }

    public var characterCount: Int {
        content.count
    }
}

/// The rules for turning note text into the name shown in tabs and the organize list.
///
/// The first meaningful line wins; a Markdown heading marker is not part of the
/// title. When the text has no usable line, the file name is used instead.
public enum NoteTitle {
    public static func title(in text: String, fallback: String) -> String {
        for line in text.components(separatedBy: "\n") {
            if let title = title(fromLine: line) { return title }
        }
        return fallback
    }

    /// Returns a copy of `text` with its title line replaced by `newTitle`.
    /// Returns the text unchanged when it has no title line.
    public static func replacingTitle(in text: String, with newTitle: String) -> String {
        var lines = text.components(separatedBy: "\n")
        guard let index = lines.firstIndex(where: { title(fromLine: $0) != nil }) else {
            return text
        }
        let line = lines[index]
        let indentation = line.prefix { $0 == " " || $0 == "\t" }
        var rest = line.dropFirst(indentation.count)
        var hashes = ""
        while rest.hasPrefix("#") {
            hashes.append("#")
            rest.removeFirst()
        }
        let head = hashes.isEmpty ? "" : "\(hashes) "
        lines[index] = "\(indentation)\(head)\(newTitle)"
        return lines.joined(separator: "\n")
    }

    /// A display-only title for the window header. Long titles are cut at a
    /// word boundary and end with an ellipsis; the note's own title line, file
    /// name, tab, and sidebar keep the full text.
    public static func shortened(_ title: String, limit: Int = 60) -> String {
        let cleaned = title
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count > limit else { return cleaned }
        guard limit > 1 else { return "…" }

        var cut = String(cleaned.prefix(limit))
        if let lastSpace = cut.lastIndex(of: " ") {
            cut = String(cut[..<lastSpace])
        }
        cut = cut.trimmingCharacters(in: .whitespacesAndNewlines)
        return cut.isEmpty ? "…" : cut + "…"
    }

    /// Splits a note into the line that provides its title and the text after
    /// it. The title convention matches `title(in:fallback:)`.
    public static func titleAndBody(in text: String) -> (title: String, body: String)? {
        let lines = text.components(separatedBy: "\n")
        guard let index = lines.firstIndex(where: { title(fromLine: $0) != nil }),
              let title = title(fromLine: lines[index]) else {
            return nil
        }
        let body = lines.dropFirst(index + 1).joined(separator: "\n")
        return (title, body)
    }

    private static func title(fromLine rawLine: String) -> String? {
        var line = rawLine.trimmingCharacters(in: .whitespaces)
        guard !line.isEmpty else { return nil }
        // A picture line is content, never the note's title. Renaming a note
        // that starts with an image must not overwrite the image line.
        if MarkdownImage.parts(in: line) != nil { return nil }
        while line.hasPrefix("#") { line.removeFirst() }
        line = line.trimmingCharacters(in: .whitespaces)
        return line.isEmpty ? nil : line
    }
}
