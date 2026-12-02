import XCTest
@testable import vNotesKit

@MainActor
final class OrganizeClickRegressionTests: XCTestCase {
    private func makeStore(at root: URL) -> NoteStore {
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let alpha = store.currentDocument!
        alpha.content = "# Alpha"
        store.save(alpha)
        store.newNote()
        let beta = store.currentDocument!
        beta.content = "# Beta"
        store.save(beta)
        store.newNote()
        let gamma = store.currentDocument!
        gamma.content = "# Gamma"
        store.save(gamma)
        _ = store.createFolder(named: "Work")
        _ = store.createFolder(named: "Personal")
        if let work = store.folders().first(where: { $0.name == "Work" }) {
            store.move(gamma, to: work.url)
        }
        store.open(urls: [alpha.fileURL!])
        return store
    }

    func testFolderSelectionIsExclusive() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesReg-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(at: root)

        let work = try XCTUnwrap(store.folders().first(where: { $0.name == "Work" }))
        let personal = try XCTUnwrap(store.folders().first(where: { $0.name == "Personal" }))

        store.selectedFolder = work.url
        store.selectedTag = nil
        XCTAssertEqual(store.selectedFolder, work.url)

        store.selectedFolder = personal.url
        store.selectedTag = nil
        XCTAssertEqual(store.selectedFolder, personal.url)
        XCTAssertNotEqual(store.selectedFolder, work.url, "only one folder should be selected")

        store.selectedFolder = nil
        XCTAssertNil(store.selectedFolder, "All Notes should clear folder selection")
    }

    func testNoteListShowsFolderScopedNotes() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesReg-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(at: root)
        let work = try XCTUnwrap(store.folders().first(where: { $0.name == "Work" }))
        let gammaURL = try XCTUnwrap(store.notes(in: work.url).first)

        XCTAssertEqual(store.notes(in: work.url).map(\.standardizedFileURL),
                       [gammaURL.standardizedFileURL])
        XCTAssertEqual(store.library.noteFiles().count, 3)
    }
}
