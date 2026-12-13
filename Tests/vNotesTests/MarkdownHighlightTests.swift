import AppKit
import XCTest
@testable import vNotesKit

@MainActor
final class MarkdownHighlightTests: XCTestCase {
    func testPreviewHighlightsTheTextAndHidesTheMarkers() {
        let rendered = MarkdownRenderer.render("Before ==marked== after",
                                               baseFont: .systemFont(ofSize: 13))
        let text = rendered.string as NSString

        XCTAssertFalse(text.contains("=="))
        let range = text.range(of: "marked")
        XCTAssertNotNil(rendered.attribute(.backgroundColor, at: range.location, effectiveRange: nil))

        let plain = text.range(of: "Before")
        XCTAssertNil(rendered.attribute(.backgroundColor, at: plain.location, effectiveRange: nil))
    }

    func testUnclosedHighlightStaysLiteral() {
        let rendered = MarkdownRenderer.render("Two = signs and one == mark",
                                               baseFont: .systemFont(ofSize: 13))
        XCTAssertTrue(rendered.string.contains("=="), rendered.string)
    }

    func testHighlightInsideCodeStaysLiteral() {
        let rendered = MarkdownRenderer.render("Use `a == b` here",
                                               baseFont: .systemFont(ofSize: 13))
        XCTAssertTrue(rendered.string.contains("a == b"), rendered.string)
    }

    func testHTMLExportWritesAMarkElement() {
        let html = MarkdownHTMLRenderer.render("Keep ==this== close",
                                               title: "Note",
                                               baseFont: .systemFont(ofSize: 13),
                                               contentWidth: nil,
                                               linkColor: .linkColor)
        XCTAssertTrue(html.contains("<mark>this</mark>"), html)
        XCTAssertTrue(html.contains("mark {"), html)
        XCTAssertFalse(html.contains("==this=="), html)
    }

    func testSpeechDropsHighlightMarkersButKeepsSingleEquals() {
        XCTAssertEqual(MarkdownSpeech.prose(from: "A ==marked== word"), "A marked word")
        XCTAssertEqual(MarkdownSpeech.prose(from: "x = 1"), "x = 1")
        XCTAssertEqual(MarkdownSpeech.prose(from: "Keep `a == b` literal"),
                       "Keep a == b literal")
    }

    func testEditorStylesTheHighlightAndDimsTheMarkers() {
        let textView = NSTextView()
        textView.string = "A ==marked== word"
        MarkdownStyler().style(textView,
                               baseFont: .systemFont(ofSize: 13),
                               enabled: true,
                               force: true)

        let ns = textView.string as NSString
        let inner = ns.range(of: "marked")
        let storage = textView.textStorage!

        XCTAssertNotNil(storage.attribute(.backgroundColor,
                                          at: inner.location,
                                          effectiveRange: nil))
        XCTAssertEqual(storage.attribute(.foregroundColor,
                                         at: ns.range(of: "==").location,
                                         effectiveRange: nil) as? NSColor,
                       .tertiaryLabelColor)
    }

    func testToggleWrapsAndUnwrapsTheSelection() {
        let text = "Keep this word"
        let (controller, textView) = makeEditor(text)
        textView.setSelectedRange((text as NSString).range(of: "this"))

        controller.toggleHighlight()
        XCTAssertEqual(textView.string, "Keep ==this== word")

        controller.toggleHighlight()
        XCTAssertEqual(textView.string, text)
    }

    func testToggleWithNoSelectionInsertsAPairAndKeepsTheCaretInside() {
        let (controller, textView) = makeEditor("Word")
        textView.setSelectedRange(NSRange(location: 4, length: 0))

        controller.toggleHighlight()

        XCTAssertEqual(textView.string, "Word====")
        XCTAssertEqual(textView.selectedRange(), NSRange(location: 6, length: 0))
    }

    func testToggleRemovesThePairTheCaretSitsBetween() {
        let (controller, textView) = makeEditor("A ==== B")
        textView.setSelectedRange(NSRange(location: 4, length: 0))

        controller.toggleHighlight()

        XCTAssertEqual(textView.string, "A  B")
        XCTAssertEqual(textView.selectedRange(), NSRange(location: 2, length: 0))
    }

    private func makeEditor(_ text: String) -> (EditorController, NSTextView) {
        let textView = NSTextView()
        textView.string = text
        textView.isEditable = true
        let controller = EditorController()
        controller.attach(textView)
        return (controller, textView)
    }
}
