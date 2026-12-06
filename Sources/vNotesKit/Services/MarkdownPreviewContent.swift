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
                     linkColor: NSColor,
                     assetBaseURL: URL? = nil,
                     maxImageWidth: CGFloat = 640) -> MarkdownPreviewContent {
        let rendered = NSMutableAttributedString(
            attributedString: MarkdownRenderer.render(source,
                                                      baseFont: baseFont,
                                                      linkColor: linkColor,
                                                      assetBaseURL: assetBaseURL,
                                                      imageMaxWidth: maxImageWidth)
        )

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3

        let fullRange = NSRange(location: 0, length: rendered.length)
        var codeBlocks: [NSRange] = []
        if fullRange.length > 0 {
            // Code blocks and table cells carry their own paragraph styles.
            // Add the body style first, then put the protected styles back, so
            // the code panel padding and the table blocks survive.
            var protectedStyles: [(NSRange, NSParagraphStyle)] = []
            rendered.enumerateAttribute(.vNotesCodeBlock,
                                        in: fullRange,
                                        options: []) { value, range, _ in
                if value != nil { codeBlocks.append(range) }
            }
            rendered.enumerateAttributes(in: fullRange, options: []) { attributes, range, _ in
                guard attributes[.vNotesCodeBlock] != nil
                        || attributes[.vNotesTableBlock] != nil,
                      let style = attributes[.paragraphStyle] as? NSParagraphStyle else {
                    return
                }
                protectedStyles.append((range, style))
            }

            rendered.addAttribute(.paragraphStyle, value: paragraph, range: fullRange)
            for (range, style) in protectedStyles {
                rendered.addAttribute(.paragraphStyle, value: style, range: range)
            }
        }

        return MarkdownPreviewContent(attributedString: rendered,
                                      paragraphStyle: paragraph,
                                      codeBlockRanges: codeBlocks)
    }
}
