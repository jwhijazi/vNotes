import XCTest
@testable import vNotesKit

/// Deletion after the sidebar's own confirmation. This path must not show the
/// model's modal alert: it runs from a SwiftUI menu action, and a modal alert
/// there used to freeze the sidebar List after the row disappeared.
@MainActor
final class NoteDeleteTests: XCTestCase {
    private var root: URL!
    private var previousOpenPaths: [String] = []
    private var previousSelectedPath: String?

    override func setUp() async throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesDelete-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        previousOpenPaths = Preferences.shared.openNotePaths
        previousSelectedPath = Preferences.shared.lastOpenNotePath
    }

    override func tearDown() async throws {
        Preferences.shared.openNotePaths = previousOpenPaths
        Preferences.shared.lastOpenNotePath = previousSelectedPath
        try? FileManager.default.removeItem(at: root)
    }

    func testConfirmedDeleteRemovesTheFileAndClosesTheTab() throws {
        let store = makeStore()
        let document = try makeNote(store, "temporary")
        let url = try XCTUnwrap(document.fileURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))

        XCTAssertTrue(store.deleteConfirmedNotes(at: [url]))

        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertFalse(store.openDocuments.contains { $0.id == document.id })
        XCTAssertFalse(FileManager.default.fileExists(atPath: document.fileURL?.path ?? ""))
    }

    func testConfirmedDeleteDeduplicatesURLs() throws {
        let store = makeStore()
        let document = try makeNote(store, "temporary")
        let url = try XCTUnwrap(document.fileURL)

        XCTAssertTrue(store.deleteConfirmedNotes(at: [url, url.standardizedFileURL]))
        XCTAssertEqual(store.statusMessage, "Note deleted")
    }

    func testConfirmedDeleteReportsAFailureForAMissingFile() throws {
        let store = makeStore()
        let missing = root.appendingPathComponent("Missing.md")

        XCTAssertFalse(store.deleteConfirmedNotes(at: [missing]))
        XCTAssertNotNil(store.errorMessage)
    }

    func testConfirmedDeleteIgnoresAnEmptyList() {
        XCTAssertFalse(makeStore().deleteConfirmedNotes(at: []))
    }

    private func makeStore() -> NoteStore {
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.trashNote = { try FileManager.default.removeItem(at: $0) }
        return store
    }

    @discardableResult
    private func makeNote(_ store: NoteStore, _ text: String) throws -> NoteDocument {
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = text
        store.save(document)
        return document
    }
}
