import XCTest
@testable import vNotesKit

@MainActor
final class Bug1ReproTests: XCTestCase {
    func testNewNoteDoesNotOverwriteOpenNote() async throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("bug1-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))

        // Note 1: type a heading, save it.
        store.newNote()
        let first = try XCTUnwrap(store.currentDocument)
        first.content = "# First note\n\nbody one"
        store.save(first)
        let firstURL = try XCTUnwrap(first.fileURL)
        print("note1 ->", firstURL.lastPathComponent)

        // Note 2: type a heading, save it.
        store.newNote()
        let second = try XCTUnwrap(store.currentDocument)
        second.content = "# Second note\n\nbody two"
        store.save(second)
        let secondURL = try XCTUnwrap(second.fileURL)
        print("note2 ->", secondURL.lastPathComponent)

        // Delete note 2's title; autosave fires via contentDidChange.
        second.content = ""
        store.contentDidChange(second)
        // wait past the autosave delay
        try? await Task.sleep(nanoseconds: 3_000_000_000)

        print("after autosave:")
        print("  note1 file:", store.library.readText(at: firstURL).prefix(60))
        print("  note2 file:", store.library.readText(at: secondURL).prefix(60))

        XCTAssertNotEqual(firstURL, secondURL, "notes got the same file")
        XCTAssertEqual(store.library.readText(at: firstURL), "# First note\n\nbody one",
                       "note 1 was overwritten by note 2")
    }
}
