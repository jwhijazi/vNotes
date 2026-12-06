import Foundation

/// A folder inside the notes library.
public struct NoteFolder: Identifiable, Hashable {
    public let url: URL
    public let name: String
    public var id: URL { url }

    /// The folder a note belongs to (nil = the library root).
    public static func folder(of noteURL: URL, in library: LibraryStore) -> URL? {
        let parent = noteURL.deletingLastPathComponent()
        let root = library.notesURL.standardizedFileURL
        let standard = parent.standardizedFileURL
        guard standard != root else { return nil }
        return standard
    }
}

/// Where vNotes keeps its managed library of notes.
public struct LibraryStore {
    public let rootURL: URL
    public let notesURL: URL
    public let historyURL: URL

    private static let noteExtensions = ["txt", "md", "markdown"]

    public init(rootURL: URL? = nil) {
        let base = rootURL ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("vNotes", isDirectory: true)
        self.rootURL = base
        self.notesURL = base.appendingPathComponent("Notes", isDirectory: true)
        self.historyURL = base.appendingPathComponent("History", isDirectory: true)
    }

    public func prepare() {
        let fm = FileManager.default
        try? fm.createDirectory(at: rootURL, withIntermediateDirectories: true)
        try? fm.createDirectory(at: notesURL, withIntermediateDirectories: true)
        try? fm.createDirectory(at: historyURL, withIntermediateDirectories: true)
    }

    // MARK: - Notes

    /// All managed notes in the library (including sub-folders), newest first.
    public func noteFiles() -> [URL] {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: notesURL,
                                             includingPropertiesForKeys: [.contentModificationDateKey],
                                             options: [.skipsHiddenFiles, .skipsPackageDescendants]) else {
            return []
        }
        var files: [URL] = []
        for case let url as URL in enumerator {
            guard Self.noteExtensions.contains(url.pathExtension.lowercased()) else { continue }
            files.append(url)
        }
        return files.sorted { lhs, rhs in
            let l = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            let r = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            return l > r
        }
    }

    /// Notes that live directly in the given folder (nil = library root).
    public func notes(in folder: URL?) -> [URL] {
        let directory = folder ?? notesURL
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: directory,
                                                        includingPropertiesForKeys: [.contentModificationDateKey],
                                                        options: [.skipsHiddenFiles]) else { return [] }
        return entries
            .filter { Self.noteExtensions.contains($0.pathExtension.lowercased()) }
            .sorted { lhs, rhs in
                let l = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                let r = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                return l > r
            }
    }

    /// Picks a free file name inside the library for a brand new note.
    public func allocateURL(in folder: URL? = nil) -> URL {
        let directory = folder ?? notesURL
        var index = noteFiles().count + 1
        var candidate = directory.appendingPathComponent("Untitled \(index).md")
        while FileManager.default.fileExists(atPath: candidate.path) {
            index += 1
            candidate = directory.appendingPathComponent("Untitled \(index).md")
        }
        return candidate
    }

    /// Picks a free file name inside the library for a note with a known title.
    public func allocateURL(named name: String, in folder: URL? = nil) -> URL {
        let directory = folder ?? notesURL
        let stem = name.isEmpty ? "Untitled" : name
        var candidate = directory.appendingPathComponent("\(stem).md")
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(stem) \(counter).md")
            counter += 1
        }
        return candidate
    }

    public func documentsCount() -> Int {
        noteFiles().count
    }

    public func readText(at url: URL) -> String {
        if let text = try? String(contentsOf: url, encoding: .utf8) { return text }
        if let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .isoLatin1) { return text }
        return ""
    }

    // MARK: - Folders

    /// The folders inside the library, sorted by name.
    public func folders() -> [NoteFolder] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: notesURL,
                                                        includingPropertiesForKeys: [.isDirectoryKey],
                                                        options: [.skipsHiddenFiles]) else { return [] }
        return entries
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
            .map { NoteFolder(url: $0, name: $0.lastPathComponent) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    @discardableResult
    public func createFolder(named name: String) throws -> NoteFolder {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let url = uniqueFolderURL(named: clean)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return NoteFolder(url: url, name: url.lastPathComponent)
    }

    public func renameFolder(_ folder: NoteFolder, to name: String) throws -> NoteFolder {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw LibraryError.invalidName }
        let destination = uniqueFolderURL(named: clean, excluding: folder.url)
        try FileManager.default.moveItem(at: folder.url, to: destination)
        return NoteFolder(url: destination, name: destination.lastPathComponent)
    }

    /// Deletes a folder. Its notes move to the library root.
    /// Returns the old-to-new note URLs so open editors can follow the move.
    @discardableResult
    public func deleteFolder(_ folder: NoteFolder) throws -> [URL: URL] {
        var moves: [URL: URL] = [:]
        for note in notes(in: folder.url) {
            let destination = notesURL.appendingPathComponent(note.lastPathComponent)
            var target = destination
            var counter = 2
            while FileManager.default.fileExists(atPath: target.path) {
                target = notesURL.appendingPathComponent("\(note.deletingPathExtension().lastPathComponent) \(counter).\(note.pathExtension)")
                counter += 1
            }
            try FileManager.default.moveItem(at: note, to: target)
            MetadataStore.moveSidecar(from: note, to: target)
            AttachmentStore.carryAssets(fromNoteAt: note, toNoteAt: target)
            moves[note] = target
        }
        try FileManager.default.removeItem(at: folder.url)
        return moves
    }

    /// Moves a note into a folder (or back to the root when `folder` is nil).
    @discardableResult
    public func moveNote(_ noteURL: URL, to folder: URL?) throws -> URL {
        let destinationFolder = folder ?? notesURL
        var destination = destinationFolder.appendingPathComponent(noteURL.lastPathComponent)
        var counter = 2
        while FileManager.default.fileExists(atPath: destination.path) {
            destination = destinationFolder
                .appendingPathComponent("\(noteURL.deletingPathExtension().lastPathComponent) \(counter).\(noteURL.pathExtension)")
            counter += 1
        }
        try FileManager.default.moveItem(at: noteURL, to: destination)
        MetadataStore.moveSidecar(from: noteURL, to: destination)
        AttachmentStore.carryAssets(fromNoteAt: noteURL, toNoteAt: destination)
        return destination
    }

    /// Renames a note file, keeping its extension and its tag sidecar.
    @discardableResult
    public func renameNote(_ noteURL: URL, to newName: String) throws -> URL {
        let clean = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw LibraryError.invalidName }
        let ext = noteURL.pathExtension
        let directory = noteURL.deletingLastPathComponent()
        var destination = directory.appendingPathComponent(ext.isEmpty ? clean : "\(clean).\(ext)")
        var counter = 2
        while FileManager.default.fileExists(atPath: destination.path) {
            // The note being renamed may itself occupy a candidate name (for
            // example a case-only rename). Treat that as the same file instead
            // of adding ever higher suffixes.
            if isSameFile(destination, as: noteURL) {
                if destination.lastPathComponent != noteURL.lastPathComponent {
                    try FileManager.default.moveItem(at: noteURL, to: destination)
                }
                return destination
            }
            destination = directory.appendingPathComponent("\(clean) \(counter)\(ext.isEmpty ? "" : ".\(ext)")")
            counter += 1
        }
        try FileManager.default.moveItem(at: noteURL, to: destination)
        MetadataStore.moveSidecar(from: noteURL, to: destination)
        return destination
    }

    /// Whether two URLs point at the same file, even when their spelling differs.
    private func isSameFile(_ first: URL, as second: URL) -> Bool {
        let fm = FileManager.default
        guard let a = try? fm.attributesOfItem(atPath: first.path),
              let b = try? fm.attributesOfItem(atPath: second.path) else { return false }
        return a[.systemFileNumber] as? UInt64 == b[.systemFileNumber] as? UInt64
    }

    // MARK: - Tags

    /// Every tag used in the library with the number of notes that use it.
    public func tagCounts() -> [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        for note in noteFiles() {
            for tag in MetadataStore.read(for: note).tags {
                counts[tag, default: 0] += 1
            }
        }
        return counts
            .map { (tag: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                if lhs.count == rhs.count { return lhs.tag < rhs.tag }
                return lhs.count > rhs.count
            }
    }

    /// Notes carrying a given tag.
    public func notes(tagged tag: String) -> [URL] {
        noteFiles().filter { MetadataStore.read(for: $0).tags.contains(tag) }
    }

    // MARK: - Helpers

    private func uniqueFolderURL(named name: String, excluding excluded: URL? = nil) -> URL {
        var candidate = notesURL.appendingPathComponent(name, isDirectory: true)
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            // The folder being renamed may already sit at the candidate path.
            if let excluded, candidate.standardizedFileURL == excluded.standardizedFileURL {
                candidate = notesURL.appendingPathComponent("\(name) \(counter)", isDirectory: true)
                counter += 1
                continue
            }
            candidate = notesURL.appendingPathComponent("\(name) \(counter)", isDirectory: true)
            counter += 1
        }
        return candidate
    }
}

public enum LibraryError: LocalizedError {
    case invalidName

    public var errorDescription: String? {
        switch self {
        case .invalidName: return "That name cannot be used."
        }
    }
}
