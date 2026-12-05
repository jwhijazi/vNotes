import AppKit
import XCTest
@testable import vNotesKit

@MainActor
final class EditorSelectionTests: XCTestCase {
    func testUpdateSelectionCapturesTheTextAndRange() {
        let controller = EditorController()
        let textView = NSTextView()
        textView.string = "Hello world"
        textView.setSelectedRange(NSRange(location: 6, length: 5))

        controller.updateSelection(from: textView)

        XCTAssertEqual(controller.selectedText, "world")
        XCTAssertEqual(controller.selectedRange, NSRange(location: 6, length: 5))
    }

    func testDetachingTheEditorClearsTheSelection() {
        let controller = EditorController()
        let textView = NSTextView()
        textView.string = "Hello"
        textView.setSelectedRange(NSRange(location: 0, length: 5))

        controller.attach(textView)
        XCTAssertEqual(controller.selectedText, "Hello")

        controller.detach(textView)
        XCTAssertEqual(controller.selectedText, "")
        XCTAssertEqual(controller.selectedRange, NSRange(location: 0, length: 0))
    }
}
