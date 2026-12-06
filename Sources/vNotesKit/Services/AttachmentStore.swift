import Foundation

/// A picture copied into the library beside its note.
public struct NoteAsset: Sendable, Equatable {
    public let url: URL
    /// Path relative to the note's folder, using `/` separators.
    public let relativePath: String

    public init(url: URL, relativePath: String) {
        self.url = url
        self.relativePath = relativePath
    }
}

/// Copies pictures into the hidden folder that sits beside a note.
///
/// A note and its folder travel together: `.My Note.assets/` is a sibling of
/// `My Note.md`, so a relative Markdown link keeps working after the pair is
/// copied outside the app. The folder starts with a dot, and `LibraryStore`
/// skips hidden files, so it never shows up as a note folder.
public enum AttachmentStore {
    public static let folderSuffix = ".assets"

    public static func assetsDirectory(forNoteAt noteURL: URL) -> URL {
        let stem = noteURL.deletingPathExtension().lastPathComponent
        let folder = ".\(safeName(stem))\(folderSuffix)"
        return noteURL.deletingLastPathComponent()
            .appendingPathComponent(folder, isDirectory: true)
    }

    /// Copies `sourceURL` into the note's assets folder and returns the path
    /// to write into Markdown. Existing files are never overwritten.
    @discardableResult
    public static func storeImage(at sourceURL: URL,
                                  forNoteAt noteURL: URL) throws -> NoteAsset {
        let directory = assetsDirectory(forNoteAt: noteURL)
        let ext = sourceURL.pathExtension.isEmpty
            ? "png"
            : sourceURL.pathExtension.lowercased()
        let base = safeName(sourceURL.deletingPathExtension().lastPathComponent)
        let destination = try allocateDestination(in: directory, base: base, ext: ext)
        try FileManager.default.copyItem(at: sourceURL, to: destination)
        return asset(at: destination, in: directory)
    }

    /// Writes image bytes, such as a pasted screenshot, into the note's
    /// assets folder.
    @discardableResult
    public static func storeImage(data: Data,
                                  fileExtension: String = "png",
                                  preferredName: String = "Pasted image",
                                  forNoteAt noteURL: URL) throws -> NoteAsset {
        let directory = assetsDirectory(forNoteAt: noteURL)
        let ext = fileExtension.isEmpty ? "png" : fileExtension.lowercased()
        let base = safeName(preferredName)
        let destination = try allocateDestination(in: directory, base: base, ext: ext)
        try data.write(to: destination, options: .atomic)
        return asset(at: destination, in: directory)
    }

    /// A file name that is safe inside a Markdown link: no spaces, no slashes,
    /// and no characters that would need percent-encoding.
    static func safeName(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics
            .union(CharacterSet(charactersIn: "-_"))
        var scalars = String.UnicodeScalarView()
        var pendingSeparator = false
        for scalar in raw.unicodeScalars {
            if allowed.contains(scalar) {
                if pendingSeparator, !scalars.isEmpty { scalars.append("-") }
                pendingSeparator = false
                scalars.append(scalar)
            } else {
                pendingSeparator = true
            }
        }
        let name = String(scalars)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-_"))
        return name.isEmpty ? "image" : String(name.prefix(60))
    }

    // MARK: - Lifecycle

    private static func allocateDestination(in directory: URL,
                                            base: String,
                                            ext: String) throws -> URL {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        var destination = directory.appendingPathComponent("\(base).\(ext)")
        var counter = 2
        while fileManager.fileExists(atPath: destination.path) {
            destination = directory.appendingPathComponent("\(base)-\(counter).\(ext)")
            counter += 1
        }
        return destination
    }

    private static func asset(at url: URL, in directory: URL) -> NoteAsset {
        NoteAsset(url: url,
                  relativePath: "\(directory.lastPathComponent)/\(url.lastPathComponent)")
    }

    /// The picture files currently in a note's assets folder.
    public static func assetFiles(forNoteAt noteURL: URL) -> [URL] {
        let directory = assetsDirectory(forNoteAt: noteURL)
        let entries = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        return entries.filter { url in
            (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
    }

    /// Moves the assets folder when its note moves to a new folder or name.
    /// Returns old-to-new file names only when two folders had to be merged.
    @discardableResult
    public static func carryAssets(fromNoteAt oldNoteURL: URL,
                                   toNoteAt newNoteURL: URL) -> [String: String] {
        transferAssets(fromNoteAt: oldNoteURL,
                       toNoteAt: newNoteURL,
                       copy: false)
    }

    /// Copies the assets folder so a new file, such as Save As, is complete.
    @discardableResult
    public static func copyAssets(fromNoteAt oldNoteURL: URL,
                                  toNoteAt newNoteURL: URL) -> [String: String] {
        transferAssets(fromNoteAt: oldNoteURL,
                       toNoteAt: newNoteURL,
                       copy: true)
    }

    /// Rewrites the relative links this app wrote after a note's folder or
    /// file name changed. Other text is left alone.
    public static func rewritingLinks(in text: String,
                                      fromNoteAt oldNoteURL: URL,
                                      toNoteAt newNoteURL: URL,
                                      renamedFiles: [String: String] = [:]) -> String {
        let oldFolder = assetsDirectory(forNoteAt: oldNoteURL).lastPathComponent
        let newFolder = assetsDirectory(forNoteAt: newNoteURL).lastPathComponent
        guard oldFolder != newFolder || !renamedFiles.isEmpty else { return text }

        var result = text
        for (oldName, newName) in renamedFiles {
            result = result.replacingOccurrences(of: "](\(oldFolder)/\(oldName))",
                                                 with: "](\(newFolder)/\(newName))")
        }
        if oldFolder != newFolder {
            result = result.replacingOccurrences(of: "](\(oldFolder)/",
                                                 with: "](\(newFolder)/")
        }
        return result
    }

    private static func transferAssets(fromNoteAt oldNoteURL: URL,
                                       toNoteAt newNoteURL: URL,
                                       copy: Bool) -> [String: String] {
        let fileManager = FileManager.default
        let oldDirectory = assetsDirectory(forNoteAt: oldNoteURL)
        let newDirectory = assetsDirectory(forNoteAt: newNoteURL)

        guard oldDirectory.standardizedFileURL != newDirectory.standardizedFileURL,
              fileManager.fileExists(atPath: oldDirectory.path) else { return [:] }
        // A case-only rename points at the same folder on the default file
        // system. Nothing to move.
        if fileManager.fileExists(atPath: newDirectory.path),
           isSameItem(oldDirectory, newDirectory) {
            return [:]
        }

        try? fileManager.createDirectory(at: newDirectory.deletingLastPathComponent(),
                                         withIntermediateDirectories: true)

        if !fileManager.fileExists(atPath: newDirectory.path) {
            do {
                if copy {
                    try fileManager.copyItem(at: oldDirectory, to: newDirectory)
                } else {
                    try fileManager.moveItem(at: oldDirectory, to: newDirectory)
                }
                return [:]
            } catch {
                // Fall through and merge file by file.
            }
        }

        var renames: [String: String] = [:]
        let entries = (try? fileManager.contentsOfDirectory(at: oldDirectory,
                                                            includingPropertiesForKeys: nil)) ?? []
        try? fileManager.createDirectory(at: newDirectory, withIntermediateDirectories: true)
        for entry in entries {
            let base = entry.deletingPathExtension().lastPathComponent
            let ext = entry.pathExtension
            var destination = newDirectory.appendingPathComponent(entry.lastPathComponent)
            var counter = 2
            while fileManager.fileExists(atPath: destination.path) {
                let name = ext.isEmpty ? "\(base)-\(counter)" : "\(base)-\(counter).\(ext)"
                destination = newDirectory.appendingPathComponent(name)
                counter += 1
            }
            do {
                if copy {
                    try fileManager.copyItem(at: entry, to: destination)
                } else {
                    try fileManager.moveItem(at: entry, to: destination)
                }
                if destination.lastPathComponent != entry.lastPathComponent {
                    renames[entry.lastPathComponent] = destination.lastPathComponent
                }
            } catch {
                continue
            }
        }
        if !copy {
            try? fileManager.removeItem(at: oldDirectory)
        }
        return renames
    }

    private static func isSameItem(_ first: URL, _ second: URL) -> Bool {
        guard let firstValues = try? first.resourceValues(forKeys: [.fileResourceIdentifierKey]),
              let secondValues = try? second.resourceValues(forKeys: [.fileResourceIdentifierKey]),
              let firstID = firstValues.fileResourceIdentifier,
              let secondID = secondValues.fileResourceIdentifier else { return false }
        return firstID.isEqual(secondID)
    }
}
