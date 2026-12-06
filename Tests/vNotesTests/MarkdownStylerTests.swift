import AppKit
import XCTest
@testable import vNotesKit

@MainActor
final class MarkdownStylerTests: XCTestCase {
    private func styled(_ text: String, size: CGFloat = 13, enabled: Bool = true) -> NSTextView {
        let textView = NSTextView()
        textView.string = text
        let styler = MarkdownStyler()
        styler.style(textView,
                     baseFont: .systemFont(ofSize: size),
                     enabled: enabled,
                     force: true)
        return textView
    }

    private func font(at range: NSRange, in textView: NSTextView) -> NSFont? {
        textView.textStorage?.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont
    }

    func testHeadingMarkersAreDimmedAndTextIsBoldAtTheSameSize() {
        let textView = styled("# Weekly plan")
        let storage = textView.textStorage!
        let markerColor = storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        let headingRange = (textView.string as NSString).range(of: "Weekly plan")
        let headingFont = font(at: headingRange, in: textView)

        XCTAssertEqual(markerColor, .tertiaryLabelColor)
        XCTAssertTrue(headingFont?.fontDescriptor.symbolicTraits.contains(.bold) ?? false)
        XCTAssertEqual(headingFont?.pointSize, 13)
        XCTAssertEqual(textView.string, "# Weekly plan")
    }

    func testInlineCodeIsMonospacedAndHasABackground() {
        let textView = styled("Use `inline code` here")
        let range = (textView.string as NSString).range(of: "inline code")
        let codeFont = font(at: range, in: textView)
        let background = textView.textStorage?.attribute(.backgroundColor,
                                                         at: range.location,
                                                         effectiveRange: nil) as? NSColor

        XCTAssertTrue(codeFont?.fontDescriptor.symbolicTraits.contains(.monoSpace) ?? false)
        XCTAssertNotNil(background)
    }

    func testLinkTitleIsAccentAndUnderlined() {
        let textView = styled("Read [the docs](https://example.com) now")
        let range = (textView.string as NSString).range(of: "the docs")
        let underline = textView.textStorage?.attribute(.underlineStyle,
                                                        at: range.location,
                                                        effectiveRange: nil) as? Int
        let color = textView.textStorage?.attribute(.foregroundColor,
                                                    at: range.location,
                                                    effectiveRange: nil) as? NSColor

        XCTAssertEqual(underline, NSUnderlineStyle.single.rawValue)
        XCTAssertNotNil(color)
        XCTAssertNotEqual(color, .labelColor)
    }

    func testImageSyntaxIsMutedAndAltIsSecondary() {
        let source = "See ![A photo](.Note.assets/Photo.png) now"
        let textView = styled(source)
        let storage = textView.textStorage!
        let ns = textView.string as NSString

        let open = ns.range(of: "![")
        let openColor = storage.attribute(.foregroundColor,
                                          at: open.location,
                                          effectiveRange: nil) as? NSColor
        XCTAssertEqual(openColor, .tertiaryLabelColor)

        let alt = ns.range(of: "A photo")
        let altColor = storage.attribute(.foregroundColor,
                                         at: alt.location,
                                         effectiveRange: nil) as? NSColor
        XCTAssertEqual(altColor, .secondaryLabelColor)
        XCTAssertNil(storage.attribute(.underlineStyle, at: alt.location, effectiveRange: nil))

        let path = ns.range(of: ".Note.assets/Photo.png")
        let pathColor = storage.attribute(.foregroundColor,
                                          at: path.location,
                                          effectiveRange: nil) as? NSColor
        XCTAssertEqual(pathColor, .tertiaryLabelColor)
        XCTAssertEqual(textView.string, source)
    }

    func testEmptyAltImageMarkersAreDimmed() {
        let textView = styled("![](a.png)")
        let color = textView.textStorage?.attribute(.foregroundColor,
                                                    at: 0,
                                                    effectiveRange: nil) as? NSColor
        XCTAssertEqual(color, .tertiaryLabelColor)
        XCTAssertEqual(textView.string, "![](a.png)")
    }

    func testLinkAfterImageStaysAccentAndUnderlined() {
        let source = "![p](a.png) and [docs](https://example.com)"
        let textView = styled(source)
        let ns = textView.string as NSString
        let docs = ns.range(of: "docs")
        let underline = textView.textStorage?.attribute(.underlineStyle,
                                                        at: docs.location,
                                                        effectiveRange: nil) as? Int
        let color = textView.textStorage?.attribute(.foregroundColor,
                                                    at: docs.location,
                                                    effectiveRange: nil) as? NSColor

        XCTAssertEqual(underline, NSUnderlineStyle.single.rawValue)
        XCTAssertNotEqual(color, .tertiaryLabelColor)
        XCTAssertNotEqual(color, .secondaryLabelColor)
    }

    func testFencedCodeIsMonospacedAndFenceMarkersAreDimmed() {
        let textView = styled("```swift\nlet x = 1\n```")
        let codeRange = (textView.string as NSString).range(of: "let x")
        let codeFont = font(at: codeRange, in: textView)
        let fenceColor = textView.textStorage?.attribute(.foregroundColor,
                                                         at: 0,
                                                         effectiveRange: nil) as? NSColor

        XCTAssertTrue(codeFont?.fontDescriptor.symbolicTraits.contains(.monoSpace) ?? false)
        XCTAssertEqual(fenceColor, .tertiaryLabelColor)
    }

    func testFencedCodeGivesTheViewAPanelRangeAndPadding() {
        let textView = NoteTextView()
        textView.string = "Before\n\n```swift\nlet x = 1\n```\n\nAfter"
        let bodyStyle = NSMutableParagraphStyle()
        bodyStyle.lineSpacing = 3
        textView.defaultParagraphStyle = bodyStyle
        let styler = MarkdownStyler()
        styler.style(textView,
                     baseFont: .systemFont(ofSize: 13),
                     enabled: true,
                     force: true)

        let ns = textView.string as NSString
        let codeRange = ns.range(of: "let x = 1")
        let closingFence = ns.range(of: "```", options: .backwards)
        XCTAssertEqual(textView.codeBlockRanges.count, 1)

        let block = textView.codeBlockRanges[0]
        XCTAssertTrue(NSLocationInRange(codeRange.location, block))
        XCTAssertTrue(NSLocationInRange(closingFence.location, block))

        let codeStyle = textView.textStorage?.attribute(.paragraphStyle,
                                                        at: codeRange.location,
                                                        effectiveRange: nil) as? NSParagraphStyle
        XCTAssertEqual(codeStyle?.headIndent, CodeBlockStyle.horizontalInset)
        XCTAssertEqual(codeStyle?.firstLineHeadIndent, CodeBlockStyle.horizontalInset)
        XCTAssertEqual(codeStyle?.tailIndent, -CodeBlockStyle.horizontalInset)
        XCTAssertEqual(codeStyle?.lineSpacing, 3)

        let firstStyle = textView.textStorage?.attribute(.paragraphStyle,
                                                         at: block.location,
                                                         effectiveRange: nil) as? NSParagraphStyle
        XCTAssertEqual(firstStyle?.paragraphSpacingBefore, CodeBlockStyle.blockSpacing)

        let lastStyle = textView.textStorage?.attribute(.paragraphStyle,
                                                        at: closingFence.location,
                                                        effectiveRange: nil) as? NSParagraphStyle
        XCTAssertEqual(lastStyle?.paragraphSpacing, CodeBlockStyle.blockSpacing)
    }

    func testUnclosedFenceStillGetsAPanel() {
        let textView = NoteTextView()
        textView.string = "Intro\n\n```\nlet x = 1"
        let styler = MarkdownStyler()
        styler.style(textView,
                     baseFont: .systemFont(ofSize: 13),
                     enabled: true,
                     force: true)

        XCTAssertEqual(textView.codeBlockRanges.count, 1)
        let ns = textView.string as NSString
        XCTAssertEqual(NSMaxRange(textView.codeBlockRanges[0]), ns.length)
    }

    func testTurningStylingOffRemovesCodePanels() {
        let textView = NoteTextView()
        textView.string = "```swift\nlet x = 1\n```"
        let styler = MarkdownStyler()
        styler.style(textView,
                     baseFont: .systemFont(ofSize: 13),
                     enabled: true,
                     force: true)
        XCTAssertFalse(textView.codeBlockRanges.isEmpty)

        styler.style(textView,
                     baseFont: .systemFont(ofSize: 13),
                     enabled: false,
                     force: true)
        XCTAssertTrue(textView.codeBlockRanges.isEmpty)
    }

    func testTurningStylingOffClearsMarkdownAttributes() {
        let textView = styled("# Heading with `code`", enabled: false)
        let headingRange = (textView.string as NSString).range(of: "Heading")
        let codeRange = (textView.string as NSString).range(of: "code")
        let headingFont = font(at: headingRange, in: textView)
        let codeFont = font(at: codeRange, in: textView)

        XCTAssertFalse(headingFont?.fontDescriptor.symbolicTraits.contains(.bold) ?? true)
        XCTAssertFalse(codeFont?.fontDescriptor.symbolicTraits.contains(.monoSpace) ?? true)
        XCTAssertNil(textView.textStorage?.attribute(.backgroundColor,
                                                     at: codeRange.location,
                                                     effectiveRange: nil))
    }

    func testStylingAttributesDoNotBecomeAnUndoStep() {
        _ = NSApplication.shared
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
        textView.allowsUndo = true
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 200),
                              styleMask: [.titled],
                              backing: .buffered,
                              defer: false)
        window.contentView = textView
        window.makeFirstResponder(textView)
        window.makeKeyAndOrderFront(nil)

        textView.string = "Hello"
        textView.undoManager?.removeAllActions()
        textView.insertText(" world", replacementRange: NSRange(location: 5, length: 0))

        let styler = MarkdownStyler()
        styler.style(textView, baseFont: .systemFont(ofSize: 13), enabled: true, force: true)
        textView.undoManager?.undo()

        XCTAssertEqual(textView.string, "Hello")
    }
}
