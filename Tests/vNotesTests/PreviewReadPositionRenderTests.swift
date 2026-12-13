import AppKit
import XCTest
@testable import vNotesKit

@MainActor
final class PreviewReadPositionRenderTests: XCTestCase {
    private func preview(_ text: String) -> LinkPreviewTextView {
        let textView = LinkPreviewTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
        textView.textContainerInset = NSSize(width: 20, height: 20)
        textView.textContainer?.containerSize = NSSize(width: 360,
                                                       height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.isEditable = false
        textView.isSelectable = true
        textView.string = text
        textView.layoutSubtreeIfNeeded()
        textView.layoutManager?.ensureLayout(for: textView.textContainer!)
        return textView
    }

    func testBarIsDrawn() throws {
        let textView = preview("Hello world")
        textView.readPositionOffset = 6

        let bounds = textView.bounds
        let rep = try XCTUnwrap(textView.bitmapImageRepForCachingDisplay(in: bounds))
        textView.cacheDisplay(in: bounds, to: rep)

        let accent = try XCTUnwrap(Palette.accentNSColor.usingColorSpace(.sRGB))
        var matches = 0
        for x in 0..<rep.pixelsWide {
            for y in 0..<rep.pixelsHigh {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if abs(color.redComponent - accent.redComponent) < 0.08,
                   abs(color.greenComponent - accent.greenComponent) < 0.08,
                   abs(color.blueComponent - accent.blueComponent) < 0.08 {
                    matches += 1
                }
            }
        }
        XCTAssertGreaterThan(matches, 20, "No accent bar pixels were drawn")
    }

    func testSelectionBecomesTheReadPosition() {
        let textView = preview("Hello world")
        textView.setSelectedRange(NSRange(location: 6, length: 0))
        textView.updateReadPosition()

        XCTAssertEqual(textView.readPositionOffset, 6)
    }

    func testSelectionOnALinkDoesNotMoveTheBar() {
        let textView = preview("Visit example.com today")
        textView.textStorage?.addAttribute(.link,
                                           value: URL(string: "https://example.com")!,
                                           range: NSRange(location: 6, length: 11))
        textView.setSelectedRange(NSRange(location: 6, length: 0))
        textView.updateReadPosition()

        XCTAssertNil(textView.readPositionOffset)
    }
}
