import AppKit

/// The one highlight tone used by `==text==`.
///
/// A warm, muted amber that keeps label text readable in both appearances.
/// It is content, not chrome: the accent still belongs to links, selection,
/// and focus. Each appearance, including Increase Contrast, gets its own
/// values so the tone never turns into a bright block.
enum MarkdownHighlightStyle {
    static var fill: NSColor {
        NSColor(name: "vNotesHighlight") { appearance in
            switch appearance.bestMatch(from: [.accessibilityHighContrastDarkAqua,
                                               .accessibilityHighContrastAqua,
                                               .darkAqua,
                                               .aqua]) {
            case .accessibilityHighContrastDarkAqua:
                return NSColor(red: 0.94, green: 0.76, blue: 0.24, alpha: 0.46)
            case .accessibilityHighContrastAqua:
                return NSColor(red: 0.95, green: 0.80, blue: 0.22, alpha: 0.58)
            case .darkAqua:
                return NSColor(red: 0.95, green: 0.78, blue: 0.26, alpha: 0.30)
            default:
                return NSColor(red: 0.98, green: 0.86, blue: 0.38, alpha: 0.42)
            }
        }
    }
}
