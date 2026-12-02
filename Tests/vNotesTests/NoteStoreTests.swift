import XCTest
@testable import vNotesKit

@MainActor
final class NoteStoreTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func makeStore() -> NoteStore {
        NoteStore(library: LibraryStore(rootURL: root))
    }

    func testSavingANewNoteWritesItToTheLibrary() throws {
        let store = makeStore()
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "# Hello\n\nWorld"

        store.save(document)

        let file = try XCTUnwrap(document.fileURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(store.library.readText(at: file), "# Hello\n\nWorld")
        XCTAssertFalse(document.isDirty)
    }

    func testOverwritingANoteKeepsThePreviousVersion() throws {
        let store = makeStore()
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "first version"
        store.save(document)

        // The snapshot interval would normally throttle this, so clear the throttle.
        Preferences.shared.snapshotInterval = 0
        defer { Preferences.shared.snapshotInterval = 60 }

        document.content = "second version"
        store.save(document)

        let snapshots = store.snapshots(for: document)
        XCTAssertEqual(snapshots.count, 1)
        XCTAssertEqual(SnapshotStore.text(of: snapshots[0]), "first version")
    }

    func testRestorePutsTheOldTextBackIntoTheNote() throws {
        let store = makeStore()
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "first version"
        store.save(document)

        Preferences.shared.snapshotInterval = 0
        defer { Preferences.shared.snapshotInterval = 60 }

        document.content = "second version"
        store.save(document)

        let snapshot = try XCTUnwrap(store.snapshots(for: document).first)
        store.restore(snapshot, into: document)
        XCTAssertEqual(document.content, "first version")
    }

    func testSearchLooksThroughTheLibraryOnDisk() throws {
        let store = makeStore()
        let file = store.library.notesURL.appendingPathComponent("Shopping.md")
        try "# List\n\nmilk and coffee".write(to: file, atomically: true, encoding: .utf8)

        store.searchQuery = "coffee"
        store.performSearch()

        XCTAssertEqual(store.searchResults.count, 1)
        XCTAssertEqual(store.searchResults.first?.fileURL?.lastPathComponent, "Shopping.md")
    }

    func testOpeningAnExistingFileDoesNotDuplicateIt() throws {
        let store = makeStore()
        let file = store.library.notesURL.appendingPathComponent("Notes.md")
        try "hello".write(to: file, atomically: true, encoding: .utf8)

        store.open(urls: [file])
        store.open(urls: [file])

        XCTAssertNotNil(store.currentDocument)
        XCTAssertEqual(store.currentDocument?.fileURL?.standardizedFileURL, file.standardizedFileURL)
    }

    func testTitleComesFromTheFirstHeadingLine() {
        let document = NoteDocument(content: "# My note\n\nbody")
        XCTAssertEqual(document.displayTitle, "My note")
    }
}
