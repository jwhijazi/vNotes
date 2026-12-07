import AppKit
import XCTest
@testable import vNotesKit

/// The preview text view registers a tooltip owner. AppKit only calls the
/// owner when the view responds to the Objective-C tooltip selector; without
/// the `NSViewToolTipOwner` conformance it falls back to the view's debug
/// description, which is what the person saw as a huge dump on hover.
@MainActor
final class MarkdownPreviewToolTipTests: XCTestCase {
    func testToolTipOwnerSelectorIsVisibleToAppKit() {
        let textView = LinkPreviewTextView(frame: .zero)
        let selector = NSSelectorFromString("view:stringForToolTip:point:userData:")
        XCTAssertTrue(textView.responds(to: selector),
                      "LinkPreviewTextView must expose the tooltip owner selector")
    }

    func testPlainTextHasNoToolTip() {
        let textView = makeTextView("Just some prose.")
        XCTAssertEqual(textView.toolTipText(at: 0), "")
    }

    func testRemoteImagePlaceholderShowsTheSaveHint() throws {
        let link = try XCTUnwrap(
            MarkdownImage.saveLink(for: URL(string: "https://example.com/a.png")!, alt: "Remote image")
        )
        let textView = makeTextView("Remote image", link: link)
        XCTAssertEqual(textView.toolTipText(at: 0), "Click to save beside the note")
    }

    func testOutOfRangeIndexHasNoToolTip() {
        let textView = makeTextView("Short")
        XCTAssertEqual(textView.toolTipText(at: 99), "")
        XCTAssertEqual(textView.toolTipText(at: -1), "")
    }

    private func makeTextView(_ text: String, link: URL? = nil) -> LinkPreviewTextView {
        let textView = LinkPreviewTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        let storage = NSTextStorage(string: text)
        if let link {
            storage.addAttribute(.link, value: link, range: NSRange(location: 0, length: storage.length))
        }
        textView.layoutManager?.replaceTextStorage(storage)
        return textView
    }
}
