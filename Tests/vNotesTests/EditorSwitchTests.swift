import XCTest
import SwiftUI
@testable import vNotesKit

/// Guards the exact bug the user hit: open note A, create note B, delete B's
/// title, and note A must still hold its own text.
@MainActor
final class EditorSwitchTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("switch-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func makeStore() -> NoteStore {
        NoteStore(library: LibraryStore(rootURL: root))
    }

    func testSwitchingNotesDoesNotWriteIntoTheWrongNote() {
        let store = makeStore()

        // Note A
        store.newNote()
        let a = try! XCTUnwrap(store.currentDocument)
        a.content = "# Note A\n\nbody A"
        store.save(a)
        let aURL = try! XCTUnwrap(a.fileURL)

        // Note B
        store.newNote()
        let b = try! XCTUnwrap(store.currentDocument)
        b.content = "# Note B\n\nbody B"
        store.save(b)
        let bURL = try! XCTUnwrap(b.fileURL)

        // Switch back to A, then to B, deleting B's title — each step must
        // leave note A's file intact.
        store.open(urls: [aURL])
        XCTAssertEqual(store.currentDocument?.fileURL?.standardizedFileURL, aURL.standardizedFileURL)
        store.open(urls: [bURL])
        XCTAssertEqual(store.currentDocument?.fileURL?.standardizedFileURL, bURL.standardizedFileURL)
        b.content = ""
        store.contentDidChange(b)
        store.save(b)

        XCTAssertEqual(store.library.readText(at: aURL), "# Note A\n\nbody A")
        XCTAssertEqual(store.library.readText(at: bURL), "")
        XCTAssertNotEqual(aURL, bURL)
    }

    func testEditorViewIsKeyedPerDocument() {
        let store = makeStore()
        store.newNote()
        let a = try! XCTUnwrap(store.currentDocument)
        XCTAssertEqual(store.currentDocument?.id, a.id)

        // The EditorAreaView body must reference .id(document.id). This test
        // reads the source as a string so it fails if the identity is removed.
        let path = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/vNotesKit/Views/EditorAreaView.swift")
        let source = try! String(contentsOf: path, encoding: .utf8)
        XCTAssertTrue(source.contains(".id(document.id)"),
                      "TextViewRepresentable must be keyed by document.id")
    }
}
