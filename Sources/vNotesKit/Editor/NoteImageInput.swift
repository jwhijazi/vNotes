import AppKit
import UniformTypeIdentifiers

/// One picture entering the note from the clipboard or a drag.
public enum NoteImageInput: Sendable, Equatable {
    /// A file on disk, such as a Finder drag or copy.
    case file(URL)
    /// Raw image bytes, such as a screenshot on the clipboard.
    case data(Data, fileExtension: String)
}

extension NoteImageInput {
    /// Reads the first usable picture from a pasteboard.
    ///
    /// Image files win over image data: a Finder copy carries both, and the
    /// original file keeps its format and quality. Remote URLs are ignored, so
    /// a note never fetches an image over the network.
    static func inputs(from pasteboard: NSPasteboard) -> [NoteImageInput] {
        let fileURLs = (pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) ?? []).compactMap { ($0 as? NSURL).map { $0 as URL } }
        let images = fileURLs.filter { url in
            guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
            return type.conforms(to: .image)
        }
        if !images.isEmpty {
            return images.map { .file($0) }
        }

        if let png = pasteboard.data(forType: .png) {
            return [.data(png, fileExtension: "png")]
        }
        if let tiff = pasteboard.data(forType: .tiff),
           let bitmap = NSBitmapImageRep(data: tiff),
           let png = bitmap.representation(using: .png, properties: [:]) {
            return [.data(png, fileExtension: "png")]
        }
        return []
    }
}
