import XCTest
@testable import vNotesKit

@MainActor
final class UnusedImageTests: XCTestCase {
    func testUnusedImageFilesFindsRemovedLink() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let noteURL = try XCTUnwrap(document.fileURL)

        let first = try storeImage(named: "first", at: noteURL)
        let second = try storeImage(named: "second", at: noteURL)
        document.content = "body\n![first](\(first.relativePath))\n"
            + "![second](\(second.relativePath))\n"
        store.save(document)
        document.content = "body\n![first](\(first.relativePath))\n"
        store.save(document)

        let unused = store.unusedImageFiles(for: document)

        XCTAssertEqual(unused.map(\.lastPathComponent), ["second.png"])
    }

    func testClosingATabRemovesTheUnusedImage() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.trashImage = { try FileManager.default.removeItem(at: $0) }
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let noteURL = try XCTUnwrap(document.fileURL)

        let kept = try storeImage(named: "kept", at: noteURL)
        let dropped = try storeImage(named: "dropped", at: noteURL)
        document.content = "body\n![kept](\(kept.relativePath))\n"
            + "![dropped](\(dropped.relativePath))\n"
        store.save(document)
        document.content = "body\n![kept](\(kept.relativePath))\n"
        store.save(document)

        store.close(id: document.id)

        XCTAssertTrue(FileManager.default.fileExists(atPath: kept.url.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dropped.url.path))
    }

    func testAFileReferencedByAnotherNoteWithTheSameFolderStays() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))

        store.newNote()
        let first = try XCTUnwrap(store.currentDocument)
        store.rename(first, to: "a b")
        let firstURL = try XCTUnwrap(first.fileURL)
        let image = try storeImage(named: "shared", at: firstURL)

        store.newNote()
        let second = try XCTUnwrap(store.currentDocument)
        store.rename(second, to: "a-b")
        let secondURL = try XCTUnwrap(second.fileURL)
        second.content = "body\n![shared](\(image.relativePath))\n"
        store.save(second)

        first.content = "body"
        store.save(first)

        XCTAssertEqual(AttachmentStore.assetsDirectory(forNoteAt: firstURL),
                       AttachmentStore.assetsDirectory(forNoteAt: secondURL))
        XCTAssertTrue(store.unusedImageFiles(for: first).isEmpty)
    }

    func testLibraryCleanupFindsUnusedAcrossNotes() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))

        store.newNote()
        let first = try XCTUnwrap(store.currentDocument)
        let firstURL = try XCTUnwrap(first.fileURL)
        let kept = try storeImage(named: "kept", at: firstURL)
        first.content = "body\n![kept](\(kept.relativePath))\n"
        store.save(first)

        store.newNote()
        let second = try XCTUnwrap(store.currentDocument)
        let secondURL = try XCTUnwrap(second.fileURL)
        let dropped = try storeImage(named: "dropped", at: secondURL)
        second.content = "body\n![dropped](\(dropped.relativePath))\n"
        store.save(second)
        second.content = "body"
        store.save(second)

        let unused = store.unusedImagesInLibrary()

        XCTAssertEqual(unused.map(\.lastPathComponent), ["dropped.png"])
    }

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("vnotes-unused-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func storeImage(named name: String, at noteURL: URL) throws -> NoteAsset {
        let source = noteURL.deletingLastPathComponent().appendingPathComponent("\(name).png")
        try Data("png".utf8).write(to: source)
        defer { try? FileManager.default.removeItem(at: source) }
        return try AttachmentStore.storeImage(at: source, forNoteAt: noteURL)
    }
}
