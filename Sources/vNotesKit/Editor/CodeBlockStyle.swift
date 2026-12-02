import AppKit

/// Geometry and fill for a fenced code block.
///
/// The source editor and the preview share this so a block reads the same in
/// both places. It changes attributes and drawing only; the note string stays
/// plain text.
enum CodeBlockStyle {
    static let cornerRadius: CGFloat = 8
    /// Space between the panel edge and the text on either side.
    static let horizontalInset: CGFloat = 12
    static let verticalInset: CGFloat = 10
    /// Space above and below the panel, before the surrounding paragraphs.
    static let blockSpacing: CGFloat = 18

    static var fill: NSColor {
        if let asset = NSColor(named: "vNotesCodeBackground") { return asset }
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return isDark
                ? NSColor.white.withAlphaComponent(0.08)
                : NSColor.black.withAlphaComponent(0.06)
        }
    }
}

extension NSAttributedString.Key {
    /// Marks a range the preview draws a code panel behind.
    static let vNotesCodeBlock = NSAttributedString.Key("vNotesCodeBlock")
}

/// Draws the rounded panel behind a fenced code block.
///
/// Both text views call this from `drawBackground(in:)`, so the panel scrolls
/// with the text and sits below the glyphs and the selection.
@MainActor
enum CodeBlockPanel {
    static func draw(_ ranges: [NSRange], in textView: NSTextView) {
        guard !ranges.isEmpty,
              let layoutManager = textView.layoutManager else { return }

        let origin = textView.textContainerOrigin
        let length = textView.textStorage?.length ?? 0

        CodeBlockStyle.fill.setFill()
        for range in ranges {
            guard range.length > 0, NSMaxRange(range) <= length else { continue }

            let glyphRange = layoutManager.glyphRange(forCharacterRange: range,
                                                      actualCharacterRange: nil)
            var fragmentRect = NSRect.null
            layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { rect, _, _, _, _ in
                fragmentRect = fragmentRect.union(rect)
            }
            guard !fragmentRect.isNull else { continue }

            let panel = NSRect(
                x: fragmentRect.minX + origin.x,
                y: fragmentRect.minY + origin.y - CodeBlockStyle.verticalInset,
                width: fragmentRect.width,
                height: fragmentRect.height + CodeBlockStyle.verticalInset * 2
            )
            NSBezierPath(roundedRect: panel,
                         xRadius: CodeBlockStyle.cornerRadius,
                         yRadius: CodeBlockStyle.cornerRadius).fill()
        }
    }
}
