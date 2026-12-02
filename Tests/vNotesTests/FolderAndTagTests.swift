import XCTest
@testable import vNotesKit

@MainActor
final class FolderAndTagTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesFolderTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func makeStore() -> NoteStore {
        NoteStore(library: LibraryStore(rootURL: root))
    }

    // MARK: - Folders

    func testCreatingAFolderListsIt() throws {
        let store = makeStore()
        let folder = try XCTUnwrap(store.createFolder(named: "Work"))
        XCTAssertEqual(folder.name, "Work")
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.url.path))
        XCTAssertEqual(store.folders().map(\.name), ["Work"])
    }

    func testDuplicateFolderNamesGetASuffix() throws {
        let store = makeStore()
        let first = try XCTUnwrap(store.createFolder(named: "Work"))
        let second = try XCTUnwrap(store.createFolder(named: "Work"))
        XCTAssertEqual(first.name, "Work")
        XCTAssertEqual(second.name, "Work 2")
        XCTAssertEqual(store.folders().count, 2)
    }

    func testNewNoteCanBeFiledStraightIntoAFolder() throws {
        let store = makeStore()
        let folder = try XCTUnwrap(store.createFolder(named: "Ideas"))
        store.newNote(in: folder.url)
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "spark"

        store.save(document)

        XCTAssertEqual(document.fileURL?.deletingLastPathComponent().lastPathComponent, "Ideas")
        XCTAssertEqual(store.notes(in: folder.url).count, 1)
    }

    func testMovingANoteBetweenFolders() throws {
        let store = makeStore()
        let work = try XCTUnwrap(store.createFolder(named: "Work"))
        let home = try XCTUnwrap(store.createFolder(named: "Home"))

        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "hello"
        store.save(document)

        store.move(document, to: work.url)
        XCTAssertEqual(store.notes(in: work.url).count, 1)
        XCTAssertEqual(store.notes(in: home.url).count, 0)

        store.move(document, to: home.url)
        XCTAssertEqual(store.notes(in: work.url).count, 0)
        XCTAssertEqual(store.notes(in: home.url).count, 1)
    }

    func testDeletingAFolderKeepsItsNotes() throws {
        let store = makeStore()
        let folder = try XCTUnwrap(store.createFolder(named: "Temp"))
        store.selectedFolder = folder.url
        store.newNote(in: folder.url)
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "keep me"
        store.save(document)

        store.deleteFolder(folder)

        XCTAssertTrue(store.folders().isEmpty)
        XCTAssertNil(store.selectedFolder, "the deleted folder cannot stay selected")
        XCTAssertEqual(store.library.noteFiles().count, 1, "the note must survive its folder")
        XCTAssertEqual(store.library.readText(at: store.library.noteFiles()[0]), "keep me")
        XCTAssertEqual(document.fileURL?.deletingLastPathComponent().lastPathComponent, "Notes",
                       "an open note follows its file to the library root")
    }

    func testRenamingAFolder() throws {
        let store = makeStore()
        let folder = try XCTUnwrap(store.createFolder(named: "Old"))
        store.selectedFolder = folder.url
        store.newNote(in: folder.url)
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "inside"
        store.save(document)

        store.renameFolder(folder, to: "New")

        XCTAssertEqual(store.folders().map(\.name), ["New"])
        XCTAssertEqual(store.selectedFolder?.lastPathComponent, "New")
        XCTAssertEqual(document.fileURL?.deletingLastPathComponent().lastPathComponent, "New")
    }

    // MARK: - Tags

    func testAddingATagStoresItNextToTheFile() throws {
        let store = makeStore()
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "tagged note"
        store.save(document)

        store.addTag("urgent", to: document)

        XCTAssertEqual(document.tags, ["urgent"])
        let sidecar = try XCTUnwrap(document.fileURL).deletingLastPathComponent()
            .appendingPathComponent(".note.md.vnotes.json")
        XCTAssertEqual(MetadataStore.read(for: try XCTUnwrap(document.fileURL)).tags, ["urgent"])
    }

    func testTagsAreNormalised() {
        XCTAssertEqual(MetadataStore.normaliseTag("Work Items"), "work-items")
        XCTAssertEqual(MetadataStore.normaliseTag("  Idea  "), "idea")
    }

    func testTagCountsAndFiltering() throws {
        let store = makeStore()
        store.newNote()
        let first = try XCTUnwrap(store.currentDocument)
        first.content = "one"
        store.save(first)
        store.addTag("shared", to: first)

        store.newNote()
        let second = try XCTUnwrap(store.currentDocument)
        second.content = "two"
        store.save(second)
        store.addTag("shared", to: second)
        store.addTag("solo", to: second)

        let counts = store.tagCounts()
        XCTAssertEqual(counts.first(where: { $0.tag == "shared" })?.count, 2)
        XCTAssertEqual(counts.first(where: { $0.tag == "solo" })?.count, 1)
        XCTAssertEqual(store.notes(tagged: "shared").count, 2)
        XCTAssertEqual(store.notes(tagged: "solo").count, 1)
    }

    func testDuplicateTagsAreNotAdded() throws {
        let store = makeStore()
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "x"
        store.save(document)

        store.addTag("same", to: document)
        store.addTag("Same", to: document)

        XCTAssertEqual(document.tags, ["same"])
    }

    func testRemovingATagEverywhere() throws {
        let store = makeStore()
        store.newNote()
        let first = try XCTUnwrap(store.currentDocument)
        first.content = "one"
        store.save(first)
        store.addTag("shared", to: first)

        store.newNote()
        let second = try XCTUnwrap(store.currentDocument)
        second.content = "two"
        store.save(second)
        store.addTag("shared", to: second)

        store.removeTagEverywhere("shared")

        XCTAssertTrue(store.tagCounts().isEmpty)
        XCTAssertEqual(store.notes(tagged: "shared").count, 0)
    }

    func testTagsSurviveReopeningTheNote() throws {
        let store = makeStore()
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "persisted"
        store.save(document)
        store.addTag("keep", to: document)
        let url = try XCTUnwrap(document.fileURL)

        store.close(id: document.id)
        store.open(urls: [url])

        let reopened = try XCTUnwrap(store.currentDocument)
        XCTAssertEqual(reopened.tags, ["keep"])
    }

    func testTheNoteTextNeverContainsTheTags() throws {
        let store = makeStore()
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "# Title\n\nplain body"
        store.save(document)
        store.addTag("secret", to: document)

        let file = try XCTUnwrap(document.fileURL)
        let text = store.library.readText(at: file)
        XCTAssertFalse(text.contains("secret"), "tags live in a sidecar, not in the note")
        XCTAssertEqual(text, "# Title\n\nplain body")
    }
}
