import SwiftUI

/// A small accent badge for an empty state.
///
/// This is the one place a brand accent is allowed to carry identity outside
/// the controls: a tinted circle behind a standard symbol. The symbol stays
/// monochrome and the badge is decorative, so VoiceOver skips it.
struct EmptyStateBadge: View {
    @Environment(\.colorScheme) private var colorScheme
    let systemImage: String

    var body: some View {
        ZStack {
            Circle()
                .fill(Palette.accent.opacity(0.12))
                .frame(width: 48, height: 48)

            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(Color(nsColor: AccentColor.text(for: Palette.accentNSColor,
                                                                 isDark: colorScheme == .dark)))
        }
        .accessibilityHidden(true)
    }
}
