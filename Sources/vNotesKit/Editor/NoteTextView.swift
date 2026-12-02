import AppKit

/// The source editor's text view.
///
/// It is a stock `NSTextView` with one addition: it paints the rounded panel
/// behind fenced code blocks. Everything else (undo, find, spell checking,
/// selection) stays native.
final class NoteTextView: NSTextView {
    /// Character ranges of the fenced blocks currently in the text.
    var codeBlockRanges: [NSRange] = [] {
        didSet {
            guard oldValue != codeBlockRanges else { return }
            needsDisplay = true
        }
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        CodeBlockPanel.draw(codeBlockRanges, in: self)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
