import XCTest
@testable import vNotesKit

/// The Markdown to prose rules. These decide what the voice says, so they
/// are pinned down here.
final class MarkdownSpeechTests: XCTestCase {
    func testHeadingKeepsItsWords() {
        let prose = MarkdownSpeech.prose(from: "# Weekly plan")
        XCTAssertEqual(prose, "Weekly plan")
    }

    func testEmphasisMarkersAreRemoved() {
        let prose = MarkdownSpeech.prose(from: "A short **bold** and *italic* note")
        XCTAssertEqual(prose, "A short bold and italic note")
    }

    func testUnderscoreEmphasisIsRemoved() {
        let prose = MarkdownSpeech.prose(from: "some _underlined_ words")
        XCTAssertEqual(prose, "some underlined words")
    }

    func testStrikethroughMarkerIsRemoved() {
        let prose = MarkdownSpeech.prose(from: "this ~~that~~ word")
        XCTAssertEqual(prose, "this that word")
    }

    func testInlineCodeKeepsItsTextWithoutBackticks() {
        let prose = MarkdownSpeech.prose(from: "Call `main()` first")
        XCTAssertEqual(prose, "Call main() first")
    }

    func testFencedCodeBlocksAreSkipped() {
        let markdown = """
        Before the code.

        ```swift
        let x = 42
        print(x)
        ```

        After the code.
        """
        let prose = MarkdownSpeech.prose(from: markdown)
        XCTAssertFalse(prose.contains("let x"))
        XCTAssertFalse(prose.contains("print"))
        XCTAssertTrue(prose.contains("Before the code."))
        XCTAssertTrue(prose.contains("After the code."))
    }

    func testTildeFencedCodeBlocksAreSkipped() {
        let markdown = """
        ~~~
        secret code
        ~~~
        visible text
        """
        let prose = MarkdownSpeech.prose(from: markdown)
        XCTAssertFalse(prose.contains("secret code"))
        XCTAssertTrue(prose.contains("visible text"))
    }

    func testUnorderedListMarkersAreRemoved() {
        let prose = MarkdownSpeech.prose(from: "- Ship the build\n- Write the notes")
        XCTAssertTrue(prose.contains("Ship the build"))
        XCTAssertTrue(prose.contains("Write the notes"))
        XCTAssertFalse(prose.contains("-"))
    }

    func testOrderedListMarkersAreRemoved() {
        let prose = MarkdownSpeech.prose(from: "1. First item\n2. Second item")
        XCTAssertTrue(prose.contains("First item"))
        XCTAssertTrue(prose.contains("Second item"))
        XCTAssertFalse(prose.contains("1."))
    }

    func testTableReadsCellsWithoutPipes() {
        let prose = MarkdownSpeech.prose(from: """
        | Name | Qty |
        | --- | ---: |
        | Apple | 2 |
        """)
        XCTAssertTrue(prose.contains("Name, Qty"))
        XCTAssertTrue(prose.contains("Apple, 2"))
        XCTAssertFalse(prose.contains("|"))
    }

    func testBlockquoteMarkerIsRemoved() {
        let prose = MarkdownSpeech.prose(from: "> Remember to tag the release.")
        XCTAssertEqual(prose, "Remember to tag the release.")
    }

    func testLinkBecomesItsTitle() {
        let prose = MarkdownSpeech.prose(from: "See [the docs](https://example.com/very/long/url)")
        XCTAssertEqual(prose, "See the docs")
        XCTAssertFalse(prose.contains("example.com"))
    }

    func testImageBecomesItsAltText() {
        let prose = MarkdownSpeech.prose(from: "Look: ![a diagram](diagram.png)")
        XCTAssertTrue(prose.contains("a diagram"))
        XCTAssertFalse(prose.contains("diagram.png"))
    }

    func testHorizontalRuleIsDropped() {
        let prose = MarkdownSpeech.prose(from: "Above\n\n---\n\nBelow")
        XCTAssertFalse(prose.contains("---"))
        XCTAssertTrue(prose.contains("Above"))
        XCTAssertTrue(prose.contains("Below"))
    }

    func testParagraphsAreSeparatedByABlankLine() {
        let prose = MarkdownSpeech.prose(from: "First paragraph.\n\nSecond paragraph.")
        XCTAssertTrue(prose.contains("\n\n"))
    }

    func testEmptyNoteProducesEmptyProse() {
        XCTAssertEqual(MarkdownSpeech.prose(from: ""), "")
        XCTAssertEqual(MarkdownSpeech.prose(from: "   \n  \n"), "")
    }

    func testNoteWithOnlyCodeProducesEmptyProse() {
        let prose = MarkdownSpeech.prose(from: "```\nlet x = 1\n```")
        XCTAssertEqual(prose, "")
    }

    func testInlineLeavesPlainTextAlone() {
        XCTAssertEqual(MarkdownSpeech.inline("Just words."), "Just words.")
    }

    func testInlineKeepsMarkersInsideCodeSpans() {
        // The asterisks are part of the code, so they stay.
        let result = MarkdownSpeech.inline("`a * b`")
        XCTAssertEqual(result, "a * b")
    }

    func testFullNoteReadsNaturally() {
        let markdown = """
        # Weekly plan

        A short **Markdown** note with `inline code` and a list:

        - Ship the vNotes 1.0 build
        - Write the release notes

        > Remember to tag the release before pushing.
        """
        let prose = MarkdownSpeech.prose(from: markdown)
        XCTAssertEqual(prose, """
        Weekly plan

        A short Markdown note with inline code and a list:

        Ship the vNotes 1.0 build

        Write the release notes

        Remember to tag the release before pushing.
        """)
    }

    func testNoMarkdownSyntaxSurvives() {
        let markdown = """
        # Title

        Some **bold**, some *italic*, `code`, [link](http://x.com), and
        > a quote.

        - item one
        """
        let prose = MarkdownSpeech.prose(from: markdown)
        for marker in ["#", "**", "`", "](", "> "] {
            XCTAssertFalse(prose.contains(marker), "prose still contains \(marker)")
        }
    }

    func testRenderedProseSkipsTheCodeBlocksThePreviewDrew() {
        let text = "Intro.\n\nlet x = 42\n\nOutro."
        let code = (text as NSString).range(of: "let x = 42")
        let prose = MarkdownSpeech.prose(fromRendered: text, skipping: [code])
        XCTAssertEqual(prose, "Intro.\n\nOutro.")
    }

    func testRenderedProseDropsPicturePlaceholdersAndAttachments() {
        let text = "A tap \u{FFFC} here.\nRemote image: A tap\nImage not found: a.png\nAfter."
        let prose = MarkdownSpeech.prose(fromRendered: text, skipping: [])
        XCTAssertEqual(prose, "A tap here.\n\nAfter.")
    }
}

@MainActor
final class PreviewReadPositionTests: XCTestCase {
    private func makePreview(_ text: String) -> LinkPreviewTextView {
        let textView = LinkPreviewTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 400))
        textView.string = text
        return textView
    }

    func testNoClickReadsTheWholePreview() throws {
        let preview = makePreview("One\n\nTwo")
        let controller = EditorController()
        controller.attachPreview(preview)

        let speech = try XCTUnwrap(controller.previewSpeechText)
        XCTAssertEqual(speech.text, "One\n\nTwo")
        XCTAssertTrue(speech.codeBlockRanges.isEmpty)
    }

    func testReadingBarStartsTheSpeechAtItsOffset() throws {
        let preview = makePreview("One\n\nTwo\n\nThree")
        let controller = EditorController()
        controller.attachPreview(preview)

        preview.readPositionOffset = 5

        let speech = try XCTUnwrap(controller.previewSpeechText)
        XCTAssertEqual(speech.text, "Two\n\nThree")
    }

    func testCodeRangesAreRebasedToTheSpokenSlice() throws {
        let preview = makePreview("One\n\nTwo\n\nThree")
        preview.codeBlockRanges = [NSRange(location: 5, length: 3)]
        let controller = EditorController()
        controller.attachPreview(preview)

        preview.readPositionOffset = 3

        let speech = try XCTUnwrap(controller.previewSpeechText)
        XCTAssertEqual(speech.text, "\n\nTwo\n\nThree")
        XCTAssertEqual(speech.codeBlockRanges, [NSRange(location: 2, length: 3)])
    }

    func testReadingFromTheEndFallsBackToTheWholeNote() throws {
        let preview = makePreview("One\n\nTwo")
        let controller = EditorController()
        controller.attachPreview(preview)

        preview.readPositionOffset = (preview.string as NSString).length

        let speech = try XCTUnwrap(controller.previewSpeechText)
        XCTAssertEqual(speech.text, "One\n\nTwo")
    }
}
