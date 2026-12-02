import Foundation

/// Per-note metadata that vNotes keeps next to the note file.
///
/// Tags live in a small hidden sidecar file (`.Note.md.vnotes.json`) so the
/// note itself stays pure Markdown - it can be opened, copied or synced with
/// any other editor without vNotes-specific markup.
public struct NoteMetadata: Codable, Equatable {
    public var tags: [String]
    /// Folder the note was filed into when it was moved (informational only).
    public var filedIn: String?

    public init(tags: [String] = [], filedIn: String? = nil) {
        self.tags = tags
        self.filedIn = filedIn
    }
}

public enum MetadataStore {
    /// The hidden sidecar URL for a note.
    public static func sidecarURL(for noteURL: URL) -> URL {
        let name = noteURL.lastPathComponent
        return noteURL.deletingLastPathComponent()
            .appendingPathComponent(".\(name).vnotes.json", isDirectory: false)
    }

    public static func read(for noteURL: URL) -> NoteMetadata {
        guard let data = try? Data(contentsOf: sidecarURL(for: noteURL)),
              let metadata = try? JSONDecoder().decode(NoteMetadata.self, from: data) else {
            return NoteMetadata()
        }
        return metadata
    }

    public static func write(_ metadata: NoteMetadata, for noteURL: URL) {
        let url = sidecarURL(for: noteURL)
        guard let data = try? JSONEncoder().encode(metadata) else { return }
        try? data.write(to: url, options: .atomic)
        var values = URLResourceValues()
        values.isHidden = true
        var mutable = url
        try? mutable.setResourceValues(values)
    }

    public static func remove(for noteURL: URL) {
        try? FileManager.default.removeItem(at: sidecarURL(for: noteURL))
    }

    /// Moves the sidecar along with the note.
    public static func moveSidecar(from source: URL, to destination: URL) {
        let from = sidecarURL(for: source)
        guard FileManager.default.fileExists(atPath: from.path) else { return }
        let to = sidecarURL(for: destination)
        try? FileManager.default.removeItem(at: to)
        try? FileManager.default.moveItem(at: from, to: to)
    }

    /// Normalises user input into a clean tag ("Work Items" -> "work-items").
    public static func normaliseTag(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed
            .lowercased()
            .replacingOccurrences(of: " ", with: "-")
    }
}
