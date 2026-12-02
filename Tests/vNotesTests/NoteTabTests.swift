import XCTest
@testable import vNotesKit

@MainActor
final class NoteTabTests: XCTestCase {
    private var root: URL!
    private var previousOpenPaths: [String] = []
    private var previousSelectedPath: String?

    override func setUp() async throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesTabs-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        previousOpenPaths = Preferences.shared.openNotePaths
        previousSelectedPath = Preferences.shared.lastOpenNotePath
    }

    override func tearDown() async throws {
        Preferences.shared.openNotePaths = previousOpenPaths
        Preferences.shared.lastOpenNotePath = previousSelectedPath
        try? FileManager.default.removeItem(at: root)
    }

    private func makeStore() -> NoteStore {
        NoteStore(library: LibraryStore(rootURL: root))
    }

    @discardableResult
    private func makeNote(_ store: NoteStore, _ text: String) throws -> NoteDocument {
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = text
        store.save(document)
        return document
    }

    func testOpeningASecondNoteKeepsTheFirstTab() throws {
        let store = makeStore()
        let first = try makeNote(store, "first")
        let second = try makeNote(store, "second")

        XCTAssertEqual(store.openDocuments.map(\.id), [first.id, second.id])
        XCTAssertEqual(store.currentDocument?.id, second.id)

        store.selectDocument(first)
        XCTAssertEqual(store.currentDocument?.id, first.id)
        XCTAssertEqual(store.openDocuments.map(\.id), [first.id, second.id])
    }

    func testOpeningAnOpenNoteSelectsItWithoutRereadingTheDisk() throws {
        let store = makeStore()
        let document = try makeNote(store, "saved")
        let url = try XCTUnwrap(document.fileURL)

        document.content = "unsaved text"
        store.open(urls: [url])

        XCTAssertEqual(store.openDocuments.count, 1)
        XCTAssertEqual(store.currentDocument?.id, document.id)
        XCTAssertEqual(document.content, "unsaved text")
    }

    func testClosingTheActiveTabSelectsItsNeighbor() throws {
        let store = makeStore()
        let first = try makeNote(store, "first")
        let second = try makeNote(store, "second")
        let third = try makeNote(store, "third")

        store.selectDocument(first)
        store.close(id: first.id)

        XCTAssertEqual(store.openDocuments.map(\.id), [second.id, third.id])
        XCTAssertEqual(store.currentDocument?.id, second.id)
    }

    func testClosingTheLastTabClearsTheEditor() throws {
        let store = makeStore()
        let document = try makeNote(store, "only")
        store.close(id: document.id)

        XCTAssertTrue(store.openDocuments.isEmpty)
        XCTAssertNil(store.currentDocument)
    }

    func testClosingABackgroundTabKeepsTheActiveTab() throws {
        let store = makeStore()
        let first = try makeNote(store, "first")
        let second = try makeNote(store, "second")

        store.selectDocument(first)
        store.close(id: second.id)

        XCTAssertEqual(store.openDocuments.map(\.id), [first.id])
        XCTAssertEqual(store.currentDocument?.id, first.id)
    }

    func testSaveAllSavesEveryOpenTab() throws {
        let store = makeStore()
        let first = try makeNote(store, "first")
        let second = try makeNote(store, "second")
        let firstURL = try XCTUnwrap(first.fileURL)
        let secondURL = try XCTUnwrap(second.fileURL)

        first.content = "first edited"
        second.content = "second edited"
        first.isDirty = true
        second.isDirty = true
        store.saveAll()

        XCTAssertEqual(store.library.readText(at: firstURL), "first edited")
        XCTAssertEqual(store.library.readText(at: secondURL), "second edited")
    }

    func testCloseOtherTabsKeepsTheActiveTab() throws {
        let store = makeStore()
        let first = try makeNote(store, "first")
        let second = try makeNote(store, "second")
        _ = try makeNote(store, "third")

        store.selectDocument(second)
        store.closeOtherTabs()

        XCTAssertEqual(store.openDocuments.map(\.id), [second.id])
        XCTAssertEqual(store.currentDocument?.id, second.id)
        XCTAssertFalse(store.openDocuments.contains(where: { $0.id == first.id }))
    }

    func testDocumentLookupFindsABackgroundTab() throws {
        let store = makeStore()
        let first = try makeNote(store, "first")
        _ = try makeNote(store, "second")
        let url = try XCTUnwrap(first.fileURL)

        XCTAssertEqual(store.document(for: url)?.id, first.id)
        XCTAssertTrue(store.isOpen(url))
    }

    func testTabSelectionWrapsAtTheEnds() throws {
        let store = makeStore()
        let first = try makeNote(store, "first")
        let second = try makeNote(store, "second")

        store.selectDocument(first)
        store.selectPreviousTab()
        XCTAssertEqual(store.currentDocument?.id, second.id)

        store.selectNextTab()
        XCTAssertEqual(store.currentDocument?.id, first.id)
    }

    func testBootstrapRestoresOpenTabsAndTheActiveTab() throws {
        let store = makeStore()
        let first = try makeNote(store, "first")
        let second = try makeNote(store, "second")
        let firstURL = try XCTUnwrap(first.fileURL)
        let secondURL = try XCTUnwrap(second.fileURL)

        let reopened = makeStore()
        reopened.bootstrap()

        XCTAssertEqual(reopened.openDocuments.compactMap(\.fileURL?.standardizedFileURL),
                       [firstURL.standardizedFileURL, secondURL.standardizedFileURL])
        XCTAssertEqual(reopened.currentDocument?.fileURL?.standardizedFileURL,
                       secondURL.standardizedFileURL)
    }
}
