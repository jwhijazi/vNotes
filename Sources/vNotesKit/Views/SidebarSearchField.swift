import AppKit
import SwiftUI

/// The library search field at the top of the sidebar.
///
/// `searchable(_:placement: .sidebar)` draws the system field with fixed
/// margins. This wrapper uses the same AppKit control so the sidebar can give
/// it a little air above and a tighter inset on the sides.
struct SidebarSearchField: NSViewRepresentable {
    /// Marks the field so the Command-Option-F focus pass picks this one and
    /// not the find bar.
    static let accessibilityIdentifier = "vNotesSidebarSearch"

    @Binding var text: String
    var placeholder: String

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.identifier = NSUserInterfaceItemIdentifier(Self.accessibilityIdentifier)
        field.placeholderString = placeholder
        field.stringValue = text
        field.controlSize = .regular
        field.sendsWholeSearchString = false
        field.sendsSearchStringImmediately = true
        field.delegate = context.coordinator
        field.target = context.coordinator
        field.action = #selector(Coordinator.textChanged(_:))
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        if field.stringValue != text {
            field.stringValue = text
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        private let text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSSearchField else { return }
            text.wrappedValue = field.stringValue
        }

        @objc func textChanged(_ sender: NSSearchField) {
            text.wrappedValue = sender.stringValue
        }
    }
}
