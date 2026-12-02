import AppKit
import Foundation

/// Tracks the note window that has focus and the stores behind every open
/// window. AppKit callbacks (open files, quit) have no SwiftUI environment, so
/// they route through this coordinator.
@MainActor
public enum NoteWindowCoordinator {
    private final class WeakStore {
        weak var value: NoteStore?
        init(_ value: NoteStore) { self.value = value }
    }

    private static var stores: [WeakStore] = []
    private static var activeBox: WeakStore?
    private static var pendingURLs: [URL] = []

    public static var activeStore: NoteStore? { activeBox?.value }

    public static func register(_ store: NoteStore) {
        prune()
        if !stores.contains(where: { $0.value === store }) {
            stores.append(WeakStore(store))
        }
        activeBox = WeakStore(store)
        flushPending(into: store)
    }

    public static func activate(_ store: NoteStore) {
        register(store)
    }

    public static func open(_ urls: [URL]) {
        if let store = activeStore {
            store.open(urls: urls)
        } else {
            pendingURLs.append(contentsOf: urls)
        }
    }

    public static func saveAll() {
        prune()
        for entry in stores {
            entry.value?.saveAll()
        }
    }

    private static func flushPending(into store: NoteStore) {
        guard !pendingURLs.isEmpty else { return }
        let urls = pendingURLs
        pendingURLs = []
        store.open(urls: urls)
    }

    private static func prune() {
        stores.removeAll { $0.value == nil }
        if activeBox?.value == nil { activeBox = nil }
    }
}
