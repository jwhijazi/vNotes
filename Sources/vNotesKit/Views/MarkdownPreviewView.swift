import AppKit
import SwiftUI

/// Renders the note as styled Markdown.
struct MarkdownPreviewView: View {
    @ObservedObject private var prefs = Preferences.shared
    @ObservedObject private var themeStore = ThemeStore.shared
    @ObservedObject var document: NoteDocument
    let controller: EditorController
    let onSaveRemoteImage: (URL, String) -> Void
    let onLocateImage: (String, String) -> Void

    var body: some View {
        MarkdownPreviewTextView(source: document.content,
                                baseFont: baseFont,
                                linkColor: linkColor,
                                maxContentWidth: contentWidth,
                                styleKey: themeStore.accent.rawValue,
                                controller: controller,
                                assetBaseURL: document.fileURL?.deletingLastPathComponent(),
                                imageMaxWidth: contentWidth ?? 640,
                                onSaveRemoteImage: onSaveRemoteImage,
                                onLocateImage: onLocateImage,
                                offersAssistantActions: true)
            .background(Color(nsColor: .textBackgroundColor))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The widest prose line, or `nil` when the person chose full width.
    private var contentWidth: CGFloat? {
        prefs.useComfortableReadingWidth ? ReadingWidth.comfortablePointWidth : nil
    }

    /// Links use the accent's text shade so they stay readable on the preview
    /// background instead of the fixed system link blue.
    private var linkColor: NSColor {
        let accent = Palette.accentNSColor
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return AccentColor.text(for: accent, isDark: isDark)
        }
    }

    private var baseFont: NSFont {
        if prefs.useMonospacedFont {
            return NSFont.monospacedSystemFont(ofSize: prefs.fontSize, weight: .regular)
        }
        return NSFont.systemFont(ofSize: prefs.fontSize)
    }
}
