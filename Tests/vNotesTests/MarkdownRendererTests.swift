import AppKit
import XCTest
@testable import vNotesKit

final class MarkdownRendererTests: XCTestCase {
    func testHeadingsGetLargerBoldFont() {
        let rendered = MarkdownRenderer.render("# Title\n\nBody", baseFont: .systemFont(ofSize: 13))
        let heading = rendered.attributedSubstring(from: NSRange(location: 0, length: 5))
        let font = heading.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        XCTAssertNotNil(font)
        XCTAssertGreaterThan(font?.pointSize ?? 0, 13)
    }

    func testBoldInlineIsBold() {
        let rendered = MarkdownRenderer.render("plain **strong** plain", baseFont: .systemFont(ofSize: 13))
        let full = rendered.string
        let range = (full as NSString).range(of: "strong")
        XCTAssertNotEqual(range.location, NSNotFound)
        let font = rendered.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont
        XCTAssertTrue(font?.fontDescriptor.symbolicTraits.contains(.bold) ?? false)
    }

    func testUnclosedMarkerStaysLiteral() {
        let rendered = MarkdownRenderer.render("a * b", baseFont: .systemFont(ofSize: 13))
        XCTAssertEqual(rendered.string.trimmingCharacters(in: .newlines), "a * b")
    }

    func testCodeBlockKeepsContent() {
        let source = """
        ```swift
        let x = 1
        ```
        """
        let rendered = MarkdownRenderer.render(source, baseFont: .systemFont(ofSize: 13))
        XCTAssertTrue(rendered.string.contains("let x = 1"))
    }

    func testListItemsRenderBullets() {
        let rendered = MarkdownRenderer.render("- one\n- two", baseFont: .systemFont(ofSize: 13))
        XCTAssertTrue(rendered.string.contains("•"))
        XCTAssertTrue(rendered.string.contains("one"))
    }

    func testListItemsAreNotDuplicated() {
        let rendered = MarkdownRenderer.render("- one\n- two\n- three", baseFont: .systemFont(ofSize: 13))
        XCTAssertEqual(rendered.string.components(separatedBy: "one").count - 1, 1)
        XCTAssertEqual(rendered.string.components(separatedBy: "two").count - 1, 1)
        XCTAssertEqual(rendered.string.components(separatedBy: "three").count - 1, 1)
    }

    func testOrderedListUsesNumbers() {
        let rendered = MarkdownRenderer.render("1. first\n2. second", baseFont: .systemFont(ofSize: 13))
        XCTAssertTrue(rendered.string.contains("1."))
        XCTAssertTrue(rendered.string.contains("2."))
    }

    func testHorizontalRuleRenders() {
        let rendered = MarkdownRenderer.render("---", baseFont: .systemFont(ofSize: 13))
        XCTAssertTrue(rendered.string.contains("───────────"))
    }

    func testLinkShowsTitleOnly() {
        let rendered = MarkdownRenderer.render("see [the docs](https://example.com)", baseFont: .systemFont(ofSize: 13))
        XCTAssertTrue(rendered.string.contains("the docs"))
        XCTAssertFalse(rendered.string.contains("example.com"))
    }

    func testHeadingsFollowTheMacTypeScaleAtDefaultSize() {
        let source = "# H1\n## H2\n### H3\n#### H4\n##### H5\n###### H6"
        let rendered = MarkdownRenderer.render(source, baseFont: .systemFont(ofSize: 13))
        let expected: [CGFloat] = [26, 22, 17, 15, 13, 13]

        for (index, size) in expected.enumerated() {
            let marker = "H\(index + 1)"
            let range = (rendered.string as NSString).range(of: marker)
            XCTAssertNotEqual(range.location, NSNotFound, "H\(index + 1) marker")
            let font = rendered.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont
            XCTAssertEqual(font?.pointSize, size, "H\(index + 1)")
        }
    }

    func testHeadingScaleScalesWithTheBodySize() {
        let rendered = MarkdownRenderer.render("# H1\n## H2", baseFont: .systemFont(ofSize: 20))
        let h1 = (rendered.string as NSString).range(of: "H1")
        let h2 = (rendered.string as NSString).range(of: "H2")

        XCTAssertEqual(
            (rendered.attribute(.font, at: h1.location, effectiveRange: nil) as? NSFont)?.pointSize,
            40
        )
        XCTAssertEqual(
            (rendered.attribute(.font, at: h2.location, effectiveRange: nil) as? NSFont)?.pointSize,
            34
        )
    }

    func testNoRenderedFontFallsBelowTenPoints() {
        let source = """
        # Title
        Body **bold** *italic* `code` [link](https://example.com)
        > quote
        - list

        ```swift
        let x = 1
        ```
        """
        let rendered = MarkdownRenderer.render(source, baseFont: .systemFont(ofSize: 10))

        rendered.enumerateAttribute(.font,
                                    in: NSRange(location: 0, length: rendered.length)) { value, range, _ in
            guard let font = value as? NSFont else { return }
            XCTAssertGreaterThanOrEqual(font.pointSize, 10, "font at \(range) is below 10 pt")
        }
    }

    func testCodeBlockLabelStaysCaptionSizedAtLargeBody() {
        let source = """
        ```swift
        let x = 1
        ```
        """
        let rendered = MarkdownRenderer.render(source, baseFont: .systemFont(ofSize: 26))
        let range = (rendered.string as NSString).range(of: "SWIFT")
        let font = rendered.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont

        XCTAssertEqual(font?.pointSize, 11)
    }

    func testCodeBlockIsTaggedForThePanelAndPadded() {
        let source = """
        ```swift
        let x = 1
        ```
        """
        let rendered = MarkdownRenderer.render(source, baseFont: .systemFont(ofSize: 13))
        let ns = rendered.string as NSString
        let labelRange = ns.range(of: "SWIFT")
        let codeRange = ns.range(of: "let x = 1")

        XCTAssertNotNil(rendered.attribute(.vNotesCodeBlock, at: labelRange.location, effectiveRange: nil))
        XCTAssertNotNil(rendered.attribute(.vNotesCodeBlock, at: codeRange.location, effectiveRange: nil))

        let labelStyle = rendered.attribute(.paragraphStyle,
                                            at: labelRange.location,
                                            effectiveRange: nil) as? NSParagraphStyle
        XCTAssertEqual(labelStyle?.headIndent, CodeBlockStyle.horizontalInset)
        XCTAssertEqual(labelStyle?.tailIndent, -CodeBlockStyle.horizontalInset)
        XCTAssertEqual(labelStyle?.lineSpacing, 3)
        XCTAssertEqual(labelStyle?.paragraphSpacingBefore, CodeBlockStyle.blockSpacing)

        let codeStyle = rendered.attribute(.paragraphStyle,
                                           at: codeRange.location,
                                           effectiveRange: nil) as? NSParagraphStyle
        XCTAssertEqual(codeStyle?.paragraphSpacing, CodeBlockStyle.blockSpacing)
    }

    func testInlineCodeIsNotATaggedBlock() {
        let rendered = MarkdownRenderer.render("use `code` here", baseFont: .systemFont(ofSize: 13))
        let range = (rendered.string as NSString).range(of: "code")
        XCTAssertNil(rendered.attribute(.vNotesCodeBlock, at: range.location, effectiveRange: nil))
    }

    func testLinksUseTheProvidedColor() {
        let rendered = MarkdownRenderer.render("see [the docs](https://example.com)",
                                               baseFont: .systemFont(ofSize: 13),
                                               linkColor: .systemPurple)
        let range = (rendered.string as NSString).range(of: "the docs")
        let color = rendered.attribute(.foregroundColor,
                                       at: range.location,
                                       effectiveRange: nil) as? NSColor

        XCTAssertEqual(color, .systemPurple)
    }

    func testLinksCarryAURL() {
        let rendered = MarkdownRenderer.render("see [the docs](https://example.com)",
                                               baseFont: .systemFont(ofSize: 13))
        let range = (rendered.string as NSString).range(of: "the docs")
        let link = rendered.attribute(.link, at: range.location, effectiveRange: nil) as? URL

        XCTAssertEqual(link, URL(string: "https://example.com"))
    }
}
