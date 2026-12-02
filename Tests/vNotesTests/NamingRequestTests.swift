import XCTest
@testable import vNotesKit

@MainActor
final class NamingRequestTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesNamingTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func makeStore() -> NoteStore {
        NoteStore(library: LibraryStore(rootURL: root))
    }

    func testNewFolderRequestCreatesAndSelectsTheFolder() {
        let store = makeStore()
        store.applyNaming(.newFolder, name: " Work ")

        XCTAssertEqual(store.folders().map(\.name), ["Work"])
        XCTAssertEqual(store.selectedFolder?.lastPathComponent, "Work")
        XCTAssertNil(store.selectedTag)
    }

    func testRenameDocumentRequestRenamesTheOpenNote() throws {
        let store = makeStore()
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "Old title\n\nbody"
        store.save(document)

        store.applyNaming(.rename(document), name: "New title")

        XCTAssertEqual(document.displayTitle, "New title")
        XCTAssertEqual(document.fileURL?.deletingPathExtension().lastPathComponent, "New title")
    }

    func testRenameFolderRequestRenamesTheFolder() throws {
        let store = makeStore()
        let folder = try XCTUnwrap(store.createFolder(named: "Work"))
        store.selectedFolder = folder.url

        store.applyNaming(.renameFolder(folder), name: "Personal")

        XCTAssertEqual(store.folders().map(\.name), ["Personal"])
        XCTAssertEqual(store.selectedFolder?.lastPathComponent, "Personal")
    }

    func testAddTagRequestAddsTheNormalisedTag() throws {
        let store = makeStore()
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "Tagged"
        store.save(document)

        store.applyNaming(.addTag(to: document), name: "  Shared  ")

        XCTAssertEqual(document.tags, ["shared"])
    }

    func testRenameNoteRequestWorksForAClosedNote() throws {
        let store = makeStore()
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "Closed note"
        store.save(document)
        let url = try XCTUnwrap(document.fileURL)
        store.close(id: document.id)

        store.applyNaming(.renameNote(at: url, name: "Closed note"), name: "Renamed note")

        let titles = try FileManager.default.contentsOfDirectory(atPath: store.library.notesURL.path)
        XCTAssertTrue(titles.contains("Renamed note.md"), "files: \(titles)")
    }
}
