import AppKit
import XCTest
@testable import vNotesKit

final class AttachmentStoreTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("vnotes-attachments-\(UUID().uuidString)",
                                    isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let root { try? FileManager.default.removeItem(at: root) }
    }

    func testCopiesIntoHiddenFolderBesideNote() throws {
        let note = try makeNote("My Note.md")
        let image = try makeFile("Photo One.png")

        let asset = try AttachmentStore.storeImage(at: image, forNoteAt: note)

        XCTAssertEqual(asset.relativePath, ".My-Note.assets/Photo-One.png")
        XCTAssertEqual(asset.url.deletingLastPathComponent().lastPathComponent,
                       ".My-Note.assets")
        XCTAssertEqual(asset.url.deletingLastPathComponent().deletingLastPathComponent(),
                       root)
        XCTAssertTrue(FileManager.default.fileExists(atPath: asset.url.path))
    }

    func testSecondImageWithSameNameGetsSuffix() throws {
        let note = try makeNote("My Note.md")
        let image = try makeFile("Photo One.png")

        let first = try AttachmentStore.storeImage(at: image, forNoteAt: note)
        let second = try AttachmentStore.storeImage(at: image, forNoteAt: note)

        XCTAssertEqual(first.relativePath, ".My-Note.assets/Photo-One.png")
        XCTAssertEqual(second.relativePath, ".My-Note.assets/Photo-One-2.png")
        XCTAssertNotEqual(first.url, second.url)
    }

    func testStoresPastedDataAsPNG() throws {
        let note = try makeNote("My Note.md")
        let bytes = Data("png-bytes".utf8)

        let asset = try AttachmentStore.storeImage(data: bytes, forNoteAt: note)

        XCTAssertEqual(asset.relativePath, ".My-Note.assets/Pasted-image.png")
        XCTAssertEqual(try Data(contentsOf: asset.url), bytes)
    }

    func testSafeNameReplacesUnsafeCharacters() {
        XCTAssertEqual(AttachmentStore.safeName("a b/c:d"), "a-b-c-d")
        XCTAssertEqual(AttachmentStore.safeName("  "), "image")
    }

    private func makeNote(_ name: String) throws -> URL {
        let url = root.appendingPathComponent(name)
        try "".write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func makeFile(_ name: String) throws -> URL {
        let url = root.appendingPathComponent(name)
        try Data("image-bytes".utf8).write(to: url)
        return url
    }
}
