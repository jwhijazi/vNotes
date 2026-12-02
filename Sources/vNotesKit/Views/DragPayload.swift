import AppKit
import CoreTransferable
import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// Internal drag type for one or more library notes.
    static let vNotesNoteList = UTType(exportedAs: "com.vnotes.note-list",
                                       conformingTo: .data)
}

/// A note drag carries every selected note, so a multi-selection moves as one.
/// The first URL is also exported as a file URL for Finder and other apps.
struct NoteDragPayload: Codable, Transferable, Sendable {
    let urls: [URL]

    init(urls: [URL]) {
        self.urls = urls
    }

    var count: Int { urls.count }

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .vNotesNoteList)
        ProxyRepresentation(exporting: { payload in
            guard let first = payload.urls.first else {
                throw CocoaError(.fileNoSuchFile)
            }
            return first
        }, importing: { url in
            NoteDragPayload(urls: [url])
        })
    }
}

extension NoteDragPayload {
    /// Carries the full multi-note payload plus a file URL for Finder.
    var itemProvider: NSItemProvider {
        let provider: NSItemProvider
        if let first = urls.first {
            provider = NSItemProvider(object: first as NSURL)
        } else {
            provider = NSItemProvider()
        }

        if let data = try? JSONEncoder().encode(self) {
            provider.registerDataRepresentation(
                forTypeIdentifier: UTType.vNotesNoteList.identifier,
                visibility: .all
            ) { completion in
                completion(data, nil)
                return nil
            }
        }
        return provider
    }

    /// Reads the multi-note payload when present, otherwise falls back to the
    /// file URL that Finder and other apps provide.
    static func load(from providers: [NSItemProvider],
                     completion: @escaping ([NoteDragPayload]) -> Void) {
        let group = DispatchGroup()
        let lock = NSLock()
        var payloads: [NoteDragPayload] = []

        func append(_ payload: NoteDragPayload) {
            lock.lock()
            payloads.append(payload)
            lock.unlock()
        }

        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.vNotesNoteList.identifier) {
                group.enter()
                provider.loadDataRepresentation(
                    forTypeIdentifier: UTType.vNotesNoteList.identifier
                ) { data, _ in
                    if let data,
                       let payload = try? JSONDecoder().decode(NoteDragPayload.self, from: data) {
                        append(payload)
                    }
                    group.leave()
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                group.enter()
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url {
                        append(NoteDragPayload(urls: [url]))
                    }
                    group.leave()
                }
            }
        }

        group.notify(queue: .main) {
            lock.lock()
            let result = payloads
            lock.unlock()
            completion(result)
        }
    }
}

extension NSItemProvider {
    /// The note file this drag carries, when the payload is a local file URL.
    ///
    /// SwiftUI's `onDrag` hands back a provider that already holds the URL as
    /// an `NSURL` item, so read it through the public API. The data is
    /// registered in-process, so the load completes synchronously; the wait is
    /// bounded so a slow or broken provider can never hang the drop handler.
    var draggedNoteURL: URL? {
        guard hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else { return nil }

        var result: URL?
        let semaphore = DispatchSemaphore(value: 0)
        _ = loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
            if let data, let url = NSURL(dataRepresentation: data, relativeTo: nil) as URL? {
                result = url
            }
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 0.5)
        return result
    }
}
