import AppKit

/// Speaks short, transient status text without moving VoiceOver focus.
enum AccessibilityAnnouncer {
    @MainActor
    static func announce(_ message: String) {
        guard !message.isEmpty else { return }
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [
                .announcement: message,
                .priority: NSAccessibilityPriorityLevel.medium.rawValue
            ]
        )
    }
}
