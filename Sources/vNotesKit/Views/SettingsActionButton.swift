import SwiftUI

/// A borderless settings action: a symbol and a label on a transparent
/// background. Destructive actions use the system red.
struct SettingsActionButton: View {
    let title: String
    let systemImage: String
    var isDestructive = false
    let action: () -> Void

    var body: some View {
        Group {
            if isDestructive {
                Button(role: .destructive, action: action) {
                    Label(title, systemImage: systemImage)
                }
                .foregroundStyle(Color(nsColor: .systemRed))
            } else {
                Button(action: action) {
                    Label(title, systemImage: systemImage)
                }
            }
        }
        .buttonStyle(.borderless)
        .contentShape(Rectangle())
        .accessibilityLabel(title)
    }
}
