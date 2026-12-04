import AppKit

/// The attributed string and code-panel ranges for a rendered Markdown note.
///
/// The live preview and PDF export both use this, so typography, paragraph
/// spacing, and fenced code panels stay identical. HTML export renders the
/// same Markdown grammar through `MarkdownHTMLRenderer`.
struct MarkdownPreviewContent {
    let attributedString: NSAttributedString
    let paragraphStyle: NSParagraphStyle
    let codeBlockRanges: [NSRange]

    static func make(source: String,
                     baseFont: NSFont,
                     linkColor: NSColor) -> MarkdownPreviewContent {
        let rendered = NSMutableAttributedString(
            attributedString: MarkdownRenderer.render(source,
                                                      baseFont: baseFont,
                                                      linkColor: linkColor)
        )

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3

        let fullRange = NSRange(location: 0, length: rendered.length)
        var codeBlocks: [NSRange] = []
        if fullRange.length > 0 {
            // Code blocks carry their own paragraph style with the panel's
            // padding, so the body style must not overwrite it.
            rendered.enumerateAttribute(.vNotesCodeBlock,
                                        in: fullRange,
                                        options: []) { value, range, _ in
                if value != nil {
                    codeBlocks.append(range)
                } else {
                    rendered.addAttribute(.paragraphStyle, value: paragraph, range: range)
                }
            }
        }

        return MarkdownPreviewContent(attributedString: rendered,
                                      paragraphStyle: paragraph,
                                      codeBlockRanges: codeBlocks)
    }
}
