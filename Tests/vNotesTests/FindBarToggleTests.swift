import AppKit
import XCTest
@testable import vNotesKit

@MainActor
final class FindBarToggleTests: XCTestCase {
    /// The find bar lives on the editor, which the store embeds. Views that
    /// only observe the store must still see the editor change.
    func testStoreForwardsEditorChanges() {
        let store = NoteStore(library: LibraryStore(rootURL: URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesFindTests-\(UUID().uuidString)")))
        var changes = 0
        let cancellable = store.objectWillChange.sink { changes += 1 }
        defer { cancellable.cancel() }

        store.editor.findVisible = true

        XCTAssertGreaterThan(changes, 0, "editor changes must reach store observers")
    }

    func testFindBarVisibilityIsObservable() {
        let store = NoteStore(library: LibraryStore(rootURL: URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesFindTests-\(UUID().uuidString)")))
        XCTAssertFalse(store.editor.findVisible)
        store.editor.findVisible.toggle()
        XCTAssertTrue(store.editor.findVisible)
        store.editor.findVisible.toggle()
        XCTAssertFalse(store.editor.findVisible)
    }

    func testFindBarViewTogglesTheEditor() {
        let store = NoteStore(library: LibraryStore(rootURL: URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesFindTests-\(UUID().uuidString)")))
        store.editor.findVisible = true
        let view = FindBarView(editor: store.editor)
        XCTAssertNotNil(view.body, "the find bar must build with a visible editor")
        XCTAssertTrue(store.editor.findVisible)
    }

    func testMatchIndexTracksTheSelectedMatch() {
        let controller = EditorController()
        let textView = NSTextView()
        textView.string = "alpha beta alpha gamma alpha"
        controller.attach(textView)

        controller.findQuery = "alpha"
        controller.updateQuery()
        XCTAssertEqual(controller.matchCount, 3)
        XCTAssertEqual(controller.currentMatchIndex, 1)

        controller.findNext()
        XCTAssertEqual(controller.currentMatchIndex, 2)

        controller.findNext()
        XCTAssertEqual(controller.currentMatchIndex, 3)

        controller.findNext()
        XCTAssertEqual(controller.currentMatchIndex, 1, "search wraps to the first match")
    }

    func testTypingAQuerySearchesFromTheCaretAnchor() {
        let controller = EditorController()
        let textView = NSTextView()
        textView.string = "Alpha research\n\nalpha beta alpha gamma alpha"
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        controller.attach(textView)
        controller.showFindBar()

        // Type one character at a time, as the field does.
        for character in "alpha" {
            controller.findQuery.append(character)
            controller.updateQuery()
        }

        XCTAssertEqual(controller.matchCount, 4)
        XCTAssertEqual(controller.currentMatchIndex, 1, "typing must not walk past the first match")
    }

    func testMatchIndexResetsForAMiss() {
        let controller = EditorController()
        let textView = NSTextView()
        textView.string = "alpha beta"
        controller.attach(textView)

        controller.findQuery = "missing"
        controller.updateQuery()
        XCTAssertEqual(controller.matchCount, 0)
        XCTAssertEqual(controller.currentMatchIndex, 0)
    }

    func testReplaceAcceptsAnEmptyReplacement() {
        let controller = EditorController()
        let textView = NSTextView()
        textView.string = "alpha beta alpha"
        controller.attach(textView)

        controller.findQuery = "alpha"
        controller.updateQuery()
        controller.replaceQuery = ""
        controller.replaceCurrent()

        XCTAssertEqual(textView.string, " beta alpha")
    }

    func testDismissFindBarHidesIt() {
        let controller = EditorController()
        controller.findVisible = true
        controller.dismissFindBar()
        XCTAssertFalse(controller.findVisible)
    }

    func testFindSearchesThePreviewWhenItIsVisible() {
        let controller = EditorController()
        let source = NSTextView()
        source.string = "Visible **Markdown** words"
        controller.attach(source)

        let preview = NSTextView()
        preview.string = "Visible Markdown words"
        controller.attachPreview(preview)

        controller.findQuery = "Markdown"
        controller.updateQuery()

        XCTAssertTrue(controller.isPreviewActive)
        XCTAssertEqual(controller.matchCount, 1)
        XCTAssertEqual(preview.selectedRange(), NSRange(location: 8, length: 8))

        controller.findQuery = "Markdown"
        controller.findNext()
        XCTAssertEqual(preview.selectedRange(), NSRange(location: 8, length: 8))
    }

    func testDetachingThePreviewReturnsFindToTheSource() {
        let controller = EditorController()
        let source = NSTextView()
        source.string = "source match"
        controller.attach(source)

        let preview = NSTextView()
        preview.string = "rendered match"
        controller.attachPreview(preview)

        controller.findQuery = "match"
        controller.updateQuery()
        XCTAssertEqual(controller.matchCount, 1)

        controller.detachPreview(preview)
        XCTAssertFalse(controller.isPreviewActive)
        XCTAssertEqual(controller.matchCount, 1)

        controller.findNext()
        XCTAssertEqual(source.selectedRange(), NSRange(location: 7, length: 5))
    }

    func testReplaceStaysInTheSourceEditor() {
        let controller = EditorController()
        let preview = NSTextView()
        preview.string = "alpha beta alpha"
        controller.attachPreview(preview)

        controller.findQuery = "alpha"
        controller.updateQuery()
        controller.replaceQuery = ""
        controller.replaceCurrent()

        XCTAssertEqual(preview.string, "alpha beta alpha", "the preview is read-only")
        XCTAssertEqual(controller.statusMessage, "Switch to editing to replace")
    }
}
