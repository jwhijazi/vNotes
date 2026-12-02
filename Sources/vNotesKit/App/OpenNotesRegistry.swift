import AppKit
import Foundation

/// Finds the window and tab that already show a note. Opening a note that is
/// already open selects its tab instead of creating a second editor on it.
@MainActor
enum OpenNotesRegistry {
    private final class Entry {
        weak var window: NSWindow?
        weak var store: NoteStore?

        init(window: NSWindow, store: NoteStore) {
            self.window = window
            self.store = store
        }
    }

    private static var entries: [URL: Entry] = [:]

    static func register(urls: [URL], window: NSWindow, store: NoteStore) {
        entries = entries.filter { $0.value.window != nil && $0.value.window !== window }
        for url in urls {
            entries[url.standardizedFileURL] = Entry(window: window, store: store)
        }
    }

    @discardableResult
    static func focus(url: URL) -> Bool {
        guard let entry = entry(for: url), let window = entry.window else { return false }
        entry.store?.selectDocument(for: url, focusEditor: false)
        window.makeKeyAndOrderFront(nil)
        return true
    }

    static func unregister(window: NSWindow) {
        entries = entries.filter { $0.value.window != nil && $0.value.window !== window }
    }

    private static func entry(for url: URL) -> Entry? {
        prune()
        return entries[url.standardizedFileURL]
    }

    private static func prune() {
        entries = entries.filter { $0.value.window != nil }
    }
}
