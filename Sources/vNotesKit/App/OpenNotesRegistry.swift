import AppKit
import Foundation

/// One window per note. The sidebar and File menu focus an existing window
/// instead of opening a second editor on the same file.
@MainActor
enum OpenNotesRegistry {
    private final class WeakWindow {
        weak var value: NSWindow?
        init(_ value: NSWindow) { self.value = value }
    }

    private static var windows: [URL: WeakWindow] = [:]

    static func register(url: URL, window: NSWindow) {
        let key = url.standardizedFileURL
        windows = windows.filter { $0.value.value != nil && $0.value.value !== window }
        windows[key] = WeakWindow(window)
    }

    static func window(for url: URL) -> NSWindow? {
        let key = url.standardizedFileURL
        windows = windows.filter { $0.value.value != nil }
        guard let window = windows[key]?.value else {
            windows[key] = nil
            return nil
        }
        return window
    }

    static func unregister(window: NSWindow) {
        windows = windows.filter { $0.value.value != nil && $0.value.value !== window }
    }
}
