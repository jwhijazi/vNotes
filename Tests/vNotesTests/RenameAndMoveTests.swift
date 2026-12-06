import XCTest
@testable import vNotesKit

@MainActor
final class RenameAndMoveTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesRenameTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func makeStore() -> NoteStore {
        NoteStore(library: LibraryStore(rootURL: root))
    }

    private func savedNote(in store: NoteStore, content: String) throws -> NoteDocument {
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = content
        store.save(document)
        return document
    }

    // MARK: - Rename

    func testRenamingANoteMovesTheFile() throws {
        let store = makeStore()
        let document = try savedNote(in: store, content: "body")
        let original = try XCTUnwrap(document.fileURL)

        store.rename(document, to: "Shopping list")

        let renamed = try XCTUnwrap(document.fileURL)
        XCTAssertNotEqual(renamed, original)
        XCTAssertEqual(renamed.lastPathComponent, "Shopping list.md")
        XCTAssertTrue(FileManager.default.fileExists(atPath: renamed.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: original.path))
        XCTAssertEqual(store.library.readText(at: renamed), "Shopping list")
        XCTAssertEqual(document.displayTitle, "Shopping list")
    }

    func testRenamingKeepsTheExtension() throws {
        let store = makeStore()
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "x"
        document.fileURL = store.library.notesURL.appendingPathComponent("Old.txt")
        try "x".write(to: document.fileURL!, atomically: true, encoding: .utf8)

        store.rename(document, to: "New")

        XCTAssertEqual(document.fileURL?.lastPathComponent, "New.txt")
    }

    func testRenamingKeepsTheTags() throws {
        let store = makeStore()
        let document = try savedNote(in: store, content: "tagged")
        store.addTag("keep", to: document)
        let original = try XCTUnwrap(document.fileURL)

        store.rename(document, to: "Renamed")

        let renamed = try XCTUnwrap(document.fileURL)
        XCTAssertEqual(MetadataStore.read(for: renamed).tags, ["keep"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: MetadataStore.sidecarURL(for: original).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: MetadataStore.sidecarURL(for: renamed).path))
    }

    func testRenamingToATakenNameGetsASuffix() throws {
        let store = makeStore()
        let first = try savedNote(in: store, content: "one")
        store.rename(first, to: "Notes")

        let second = try savedNote(in: store, content: "two")
        store.rename(second, to: "Notes")

        XCTAssertEqual(first.fileURL?.lastPathComponent, "Notes.md")
        XCTAssertEqual(second.fileURL?.lastPathComponent, "Notes 2.md")
    }

    func testRenamingWithABlankNameDoesNothing() throws {
        let store = makeStore()
        let document = try savedNote(in: store, content: "body")
        let original = try XCTUnwrap(document.fileURL)

        store.rename(document, to: "   ")

        XCTAssertEqual(document.fileURL, original)
    }

    func testRenameUpdatesTheTitleLine() throws {
        let store = makeStore()
        let document = try savedNote(in: store, content: "# Title\n\nbody text")
        store.rename(document, to: "Something else")
        XCTAssertEqual(document.content, "# Something else\n\nbody text")
        XCTAssertEqual(store.library.readText(at: try XCTUnwrap(document.fileURL)),
                       "# Something else\n\nbody text")
    }

    func testRenamingANoteCarriesAssetsAndRewritesLinks() throws {
        let store = makeStore()
        let document = try savedNote(in: store, content: "body")
        let asset = try addImage(to: document, in: store)

        store.rename(document, to: "Renamed")

        let renamed = try XCTUnwrap(document.fileURL)
        let newAsset = AttachmentStore.assetsDirectory(forNoteAt: renamed)
            .appendingPathComponent("pic.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: newAsset.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: asset.url.path))
        XCTAssertTrue(document.content.contains("](.Renamed.assets/pic.png)"))
        XCTAssertEqual(store.library.readText(at: renamed), document.content)
    }

    func testRenamingAnUnopenedNoteCarriesAssets() throws {
        let store = makeStore()
        let document = try savedNote(in: store, content: "body")
        _ = try addImage(to: document, in: store)
        let oldURL = try XCTUnwrap(document.fileURL)
        store.close(id: document.id)

        store.renameNote(at: oldURL, to: "Closed")

        let destination = oldURL.deletingLastPathComponent()
            .appendingPathComponent("Closed.md")
        let asset = AttachmentStore.assetsDirectory(forNoteAt: destination)
            .appendingPathComponent("pic.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: asset.path))
        XCTAssertTrue(store.library.readText(at: destination)
            .contains("](.Closed.assets/pic.png)"))
    }

    // MARK: - Move (what a drag onto a folder does)

    func testMovingANoteBetweenFolders() throws {
        let store = makeStore()
        let work = try XCTUnwrap(store.createFolder(named: "Work"))
        let home = try XCTUnwrap(store.createFolder(named: "Home"))
        let document = try savedNote(in: store, content: "dragged")

        store.move(document, to: work.url)

        XCTAssertEqual(document.fileURL?.deletingLastPathComponent().lastPathComponent, "Work")
        XCTAssertEqual(store.notes(in: work.url).count, 1)
        XCTAssertEqual(store.notes(in: home.url).count, 0)
        XCTAssertEqual(store.library.readText(at: try XCTUnwrap(document.fileURL)), "dragged")
    }

    func testMovingToTheRootTakesTheNoteOutOfItsFolder() throws {
        let store = makeStore()
        let work = try XCTUnwrap(store.createFolder(named: "Work"))
        let document = try savedNote(in: store, content: "dragged")

        store.move(document, to: work.url)
        store.move(document, to: nil)

        XCTAssertEqual(document.fileURL?.deletingLastPathComponent().lastPathComponent, "Notes")
        XCTAssertEqual(store.notes(in: work.url).count, 0)
    }

    func testMovingKeepsTheTags() throws {
        let store = makeStore()
        let work = try XCTUnwrap(store.createFolder(named: "Work"))
        let document = try savedNote(in: store, content: "tagged")
        store.addTag("keep", to: document)

        store.move(document, to: work.url)

        let moved = try XCTUnwrap(document.fileURL)
        XCTAssertEqual(MetadataStore.read(for: moved).tags, ["keep"])
    }

    func testMovingOntoAnExistingNameKeepsBothNotes() throws {
        let store = makeStore()
        let work = try XCTUnwrap(store.createFolder(named: "Work"))
        let first = try savedNote(in: store, content: "one")
        let second = try savedNote(in: store, content: "two")

        store.move(first, to: work.url)
        store.move(second, to: work.url)

        XCTAssertEqual(store.notes(in: work.url).count, 2)
        XCTAssertNotEqual(first.fileURL, second.fileURL)
    }

    func testDocumentLookupByURL() throws {
        let store = makeStore()
        let document = try savedNote(in: store, content: "body")
        let url = try XCTUnwrap(document.fileURL)

        XCTAssertEqual(store.document(for: url)?.id, document.id)
        XCTAssertNil(store.document(for: root.appendingPathComponent("nope.md")))
    }

    func testMovingANoteCarriesItsAssets() throws {
        let store = makeStore()
        let work = try XCTUnwrap(store.createFolder(named: "Work"))
        let document = try savedNote(in: store, content: "body")
        let asset = try addImage(to: document, in: store)

        store.move(document, to: work.url)

        let movedURL = try XCTUnwrap(document.fileURL)
        let movedAsset = AttachmentStore.assetsDirectory(forNoteAt: movedURL)
            .appendingPathComponent("pic.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: movedAsset.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: asset.url.path))
        XCTAssertEqual(document.content, "body\n![pic](\(asset.relativePath))\n")
    }

    func testDeletingAFolderCarriesAssetsToTheRoot() throws {
        let store = makeStore()
        let work = try XCTUnwrap(store.createFolder(named: "Work"))
        let document = try savedNote(in: store, content: "body")
        store.move(document, to: work.url)
        let noteInWork = try XCTUnwrap(document.fileURL)
        let source = root.appendingPathComponent("pic.png")
        try Data("png".utf8).write(to: source)
        let asset = try AttachmentStore.storeImage(at: source, forNoteAt: noteInWork)
        document.content = "body\n![pic](\(asset.relativePath))\n"
        store.save(document)

        store.deleteFolder(work)

        let movedURL = try XCTUnwrap(document.fileURL)
        XCTAssertEqual(movedURL.deletingLastPathComponent().lastPathComponent, "Notes")
        let movedAsset = AttachmentStore.assetsDirectory(forNoteAt: movedURL)
            .appendingPathComponent("pic.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: movedAsset.path))
        XCTAssertEqual(document.content, "body\n![pic](\(asset.relativePath))\n")
    }

    // MARK: - Helpers

    @discardableResult
    private func addImage(to document: NoteDocument, in store: NoteStore) throws -> NoteAsset {
        let noteURL = try XCTUnwrap(document.fileURL)
        let source = root.appendingPathComponent("pic.png")
        try Data("png".utf8).write(to: source)
        let asset = try AttachmentStore.storeImage(at: source, forNoteAt: noteURL)
        document.content += "\n![pic](\(asset.relativePath))\n"
        store.save(document)
        return asset
    }
}
