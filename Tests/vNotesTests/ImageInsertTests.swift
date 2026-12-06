import AppKit
import XCTest
@testable import vNotesKit

@MainActor
final class ImageInsertTests: XCTestCase {
    func testInsertingPastedDataWritesAssetAndMarkdown() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "body"
        store.save(document)
        let textView = attachEditor(to: store, text: "body")

        let inserted = store.insertImages(
            [.data(try makePNGData(), fileExtension: "png")],
            in: document
        )

        XCTAssertTrue(inserted)
        let noteURL = try XCTUnwrap(document.fileURL)
        let asset = AttachmentStore.assetsDirectory(forNoteAt: noteURL)
            .appendingPathComponent("Pasted-image.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: asset.path))
        XCTAssertTrue(textView.string.contains("![Pasted image]("))
        XCTAssertTrue(textView.string.contains("Pasted-image.png"))
    }

    func testInsertingAFileUsesTheFileNameAsAltText() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let textView = attachEditor(to: store, text: "")
        let source = root.appendingPathComponent("Holiday Photo.png")
        try makePNGData().write(to: source)

        XCTAssertTrue(store.insertImages([.file(source)], in: document))

        XCTAssertTrue(textView.string.contains("![Holiday Photo]("))
        XCTAssertTrue(textView.string.contains("Holiday-Photo.png"))
    }

    func testProvidedAltTextIsUsed() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let textView = attachEditor(to: store, text: "")
        let source = root.appendingPathComponent("Photo.png")
        try makePNGData().write(to: source)

        XCTAssertTrue(store.insertImages([.file(source)],
                                         in: document,
                                         altText: "A red bicycle"))

        XCTAssertTrue(textView.string.contains("![A red bicycle]("))
        XCTAssertFalse(textView.string.contains("![Photo]("))
    }

    func testEmptyAltTextIsKept() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let textView = attachEditor(to: store, text: "")

        XCTAssertTrue(store.insertImages(
            [.data(try makePNGData(), fileExtension: "png")],
            in: document,
            altText: ""
        ))

        XCTAssertTrue(textView.string.contains("![]("))
    }

    func testInsertingIntoAnotherDocumentIsIgnored() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let first = try XCTUnwrap(store.currentDocument)
        store.newNote()
        let second = try XCTUnwrap(store.currentDocument)
        _ = attachEditor(to: store, text: "")
        XCTAssertNotEqual(first.id, second.id)

        XCTAssertFalse(store.insertImages([.data(Data("x".utf8), fileExtension: "png")],
                                          in: first))
    }

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("vnotes-insert-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func attachEditor(to store: NoteStore, text: String) -> NoteTextView {
        let textView = NoteTextView(frame: NSRect(x: 0, y: 0, width: 320, height: 200))
        textView.isEditable = true
        textView.allowsUndo = true
        textView.string = text
        store.editor.attach(textView)
        return textView
    }

    private func makePNGData() throws -> Data {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil,
                                                    pixelsWide: 4,
                                                    pixelsHigh: 2,
                                                    bitsPerSample: 8,
                                                    samplesPerPixel: 4,
                                                    hasAlpha: true,
                                                    isPlanar: false,
                                                    colorSpaceName: .deviceRGB,
                                                    bytesPerRow: 0,
                                                    bitsPerPixel: 0))
        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }
}
