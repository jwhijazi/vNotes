import XCTest
@testable import vNotesKit

@MainActor
final class SidecarRenameTests: XCTestCase {
    func testRenameMovesSidecar() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("sidecar-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let doc = try XCTUnwrap(store.currentDocument)
        doc.content = "tagged"
        store.save(doc)
        store.addTag("keep", to: doc)
        let oldURL = try XCTUnwrap(doc.fileURL)
        let oldSidecar = MetadataStore.sidecarURL(for: oldURL)
        print("before: note exists=\(FileManager.default.fileExists(atPath: oldURL.path)) sidecar exists=\(FileManager.default.fileExists(atPath: oldSidecar.path))")

        store.rename(doc, to: "NewName")
        let newURL = try XCTUnwrap(doc.fileURL)
        let newSidecar = MetadataStore.sidecarURL(for: newURL)
        print("after:  note=\(newURL.lastPathComponent) exists=\(FileManager.default.fileExists(atPath: newURL.path))")
        print("        old note gone=\(!FileManager.default.fileExists(atPath: oldURL.path))")
        print("        old sidecar gone=\(!FileManager.default.fileExists(atPath: oldSidecar.path))")
        print("        new sidecar exists=\(FileManager.default.fileExists(atPath: newSidecar.path)) tags=\(MetadataStore.read(for: newURL).tags)")

        XCTAssertTrue(FileManager.default.fileExists(atPath: newURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldSidecar.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: newSidecar.path))
        XCTAssertEqual(MetadataStore.read(for: newURL).tags, ["keep"])
    }
}
