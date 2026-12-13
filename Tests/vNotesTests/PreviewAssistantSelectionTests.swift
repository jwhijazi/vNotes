import AppKit
import XCTest
@testable import vNotesKit

@MainActor
final class PreviewAssistantSelectionTests: XCTestCase {
    private func makePreview(_ text: String) -> LinkPreviewTextView {
        let textView = LinkPreviewTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
        textView.textContainerInset = NSSize(width: 20, height: 20)
        textView.textContainer?.containerSize = NSSize(width: 360,
                                                       height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.string = text
        return textView
    }

    func testPreviewSelectionBecomesTheAssistantContext() {
        let preview = makePreview("One two three")
        let controller = EditorController()
        controller.attachPreview(preview)

        preview.setSelectedRange(NSRange(location: 4, length: 3))
        controller.updatePreviewSelection(from: preview)

        XCTAssertEqual(controller.selectedText, "two")
        XCTAssertEqual(controller.selectedRange, NSRange(location: 0, length: 0))
    }

    func testCollapsedPreviewSelectionClearsTheContext() {
        let preview = makePreview("One two three")
        let controller = EditorController()
        controller.attachPreview(preview)

        preview.setSelectedRange(NSRange(location: 4, length: 3))
        controller.updatePreviewSelection(from: preview)
        preview.setSelectedRange(NSRange(location: 4, length: 0))
        controller.updatePreviewSelection(from: preview)

        XCTAssertEqual(controller.selectedText, "")
    }

    func testLeavingThePreviewClearsTheContext() {
        let preview = makePreview("One two three")
        let controller = EditorController()
        controller.attachPreview(preview)

        preview.setSelectedRange(NSRange(location: 4, length: 3))
        controller.updatePreviewSelection(from: preview)
        controller.detachPreview(preview)

        XCTAssertEqual(controller.selectedText, "")
        XCTAssertEqual(controller.selectedRange, NSRange(location: 0, length: 0))
    }

    func testAssistantMenuNeedsASelection() throws {
        let preview = makePreview("One two three")
        preview.onAssistantAction = { _ in }
        XCTAssertNil(preview.assistantMenu())

        preview.setSelectedRange(NSRange(location: 0, length: 3))
        let menu = try XCTUnwrap(preview.assistantMenu())
        XCTAssertEqual(menu.submenu?.items.map(\.title),
                       ["Ask Assistant", "Explain", "Summarize"])
    }

    func testAssistantMenuRunsTheChosenAction() throws {
        let preview = makePreview("One two three")
        preview.setSelectedRange(NSRange(location: 4, length: 3))

        var received: AssistantSelectionAction?
        preview.onAssistantAction = { received = $0 }

        let menu = try XCTUnwrap(preview.assistantMenu())
        let explain = try XCTUnwrap(menu.submenu?.item(at: 1))
        _ = explain.target?.perform(explain.action, with: explain)

        XCTAssertEqual(received?.rawValue, "explain")
    }
}
