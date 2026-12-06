import AppKit
import PDFKit
import XCTest
@testable import vNotesKit

/// End-to-end checks for the image feature: clipboard, drop payloads, preview,
/// both exports, rename, move, and library visibility.
@MainActor
final class ImageFeatureTests: XCTestCase {
    func testPasteSurvivesPreviewHTMLAndPDF() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let textView = attachEditor(to: store, text: "")

        XCTAssertTrue(store.insertImages(
            [.data(try makePNGData(), fileExtension: "png")],
            in: document,
            altText: "Pasted shot"
        ))

        let noteURL = try XCTUnwrap(document.fileURL)
        let directory = noteURL.deletingLastPathComponent()
        let asset = try XCTUnwrap(AttachmentStore.assetFiles(forNoteAt: noteURL).first)
        document.content = textView.string
        store.save(document)

        let preview = MarkdownPreviewContent.make(
            source: document.content,
            baseFont: .systemFont(ofSize: 13),
            linkColor: .linkColor,
            assetBaseURL: directory
        )
        XCTAssertNotNil(preview.attributedString.attribute(.attachment,
                                                           at: 0,
                                                           effectiveRange: nil))

        let html = MarkdownHTMLRenderer.render(
            document.content,
            title: "Pasted shot",
            baseFont: .systemFont(ofSize: 13),
            contentWidth: ReadingWidth.comfortablePointWidth,
            assetBaseURL: directory
        )
        XCTAssertTrue(html.contains("<img src=\"data:image/png;base64,"))
        let encoded = try XCTUnwrap(html.components(separatedBy: "base64,").last?
            .components(separatedBy: "\"").first)
        XCTAssertEqual(Data(base64Encoded: encoded),
                       try Data(contentsOf: asset))

        let pdf = root.appendingPathComponent("note.pdf")
        try NoteExporter.write(
            content: document.content,
            title: "Pasted shot",
            format: .pdf,
            to: pdf,
            style: NoteExportStyle(baseFont: .systemFont(ofSize: 13),
                                   contentWidth: ReadingWidth.comfortablePointWidth),
            assetBaseURL: directory
        )
        let data = try Data(contentsOf: pdf)
        XCTAssertTrue(data.starts(with: Data("%PDF".utf8)))
        XCTAssertGreaterThan(data.count, 500)
        XCTAssertGreaterThan(PDFDocument(url: pdf)?.pageCount ?? 0, 0)
    }

    func testDroppingSeveralFilesInsertsEveryPicture() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let textView = attachEditor(to: store, text: "")
        let first = try writePNG(named: "one.png", in: root)
        let second = try writePNG(named: "two.png", in: root)

        let pasteboard = NSPasteboard(name: .init("vnotes.drop.\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.writeObjects([first as NSURL, second as NSURL])
        let inputs = NoteImageInput.inputs(from: pasteboard)
        XCTAssertEqual(inputs.count, 2)

        XCTAssertTrue(store.insertImages(inputs, in: document))

        let noteURL = try XCTUnwrap(document.fileURL)
        let assets = AttachmentStore.assetFiles(forNoteAt: noteURL)
        XCTAssertEqual(assets.count, 2)
        XCTAssertEqual(Set(assets.map(\.lastPathComponent)).count, 2)
        XCTAssertEqual(textView.string.components(separatedBy: "![").count - 1, 2)
    }

    func testRenameThenMoveKeepsThePictureAndTheLink() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let textView = attachEditor(to: store, text: "")
        let source = try writePNG(named: "Photo.png", in: root)
        XCTAssertTrue(store.insertImages([.file(source)],
                                         in: document,
                                         altText: "Photo"))
        document.content = textView.string
        store.save(document)

        store.rename(document, to: "Renamed Photo")
        let renamed = try XCTUnwrap(document.fileURL)
        let renamedAssets = AttachmentStore.assetsDirectory(forNoteAt: renamed)
        XCTAssertTrue(FileManager.default.fileExists(atPath: renamedAssets.path))
        XCTAssertTrue(document.content.contains(".Renamed-Photo.assets/Photo.png"))

        let work = try XCTUnwrap(store.createFolder(named: "Work"))
        store.move(document, to: work.url)
        let moved = try XCTUnwrap(document.fileURL)
        let movedAssets = AttachmentStore.assetsDirectory(forNoteAt: moved)
        XCTAssertEqual(moved.deletingLastPathComponent().lastPathComponent, "Work")
        XCTAssertEqual(movedAssets.deletingLastPathComponent().lastPathComponent, "Work")
        XCTAssertTrue(FileManager.default.fileExists(atPath: movedAssets.path))

        let preview = MarkdownPreviewContent.make(
            source: document.content,
            baseFont: .systemFont(ofSize: 13),
            linkColor: .linkColor,
            assetBaseURL: moved.deletingLastPathComponent()
        )
        XCTAssertNotNil(preview.attributedString.attribute(.attachment,
                                                           at: 0,
                                                           effectiveRange: nil))
    }

    func testRelinkingAMissingImageCopiesAndCanBeUndone() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let missing = "![Missing](.Old.assets/gone.png)"
        document.content = missing + "\n"
        store.save(document)
        let found = try writePNG(named: "Found.png", in: root)

        store.undoManager.beginUndoGrouping()
        XCTAssertTrue(try store.relinkImage(path: ".Old.assets/gone.png",
                                            at: found,
                                            in: document))
        store.undoManager.endUndoGrouping()

        let noteURL = try XCTUnwrap(document.fileURL)
        let asset = AttachmentStore.assetsDirectory(forNoteAt: noteURL)
            .appendingPathComponent("Found.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: asset.path))
        XCTAssertTrue(document.content.contains("![Missing]("))
        XCTAssertFalse(document.content.contains(".Old.assets/gone.png"))

        store.undoManager.undo()
        XCTAssertEqual(document.content, missing + "\n")
        store.save(document)
    }

    func testMissingPictureShowsAPlaceholderInsteadOfCrashing() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let note = root.appendingPathComponent("Note.md")
        try "![Gone](.Note.assets/gone.png)".write(to: note,
                                                   atomically: true,
                                                   encoding: .utf8)

        let preview = MarkdownPreviewContent.make(
            source: "![Gone](.Note.assets/gone.png)",
            baseFont: .systemFont(ofSize: 13),
            linkColor: .linkColor,
            assetBaseURL: root
        )
        XCTAssertTrue(preview.attributedString.string.contains("Image not found: Gone"))
        XCTAssertNil(preview.attributedString.attribute(.attachment,
                                                        at: 0,
                                                        effectiveRange: nil))

        let html = MarkdownHTMLRenderer.render(
            "![Gone](.Note.assets/gone.png)",
            title: "Note",
            baseFont: .systemFont(ofSize: 13),
            contentWidth: nil,
            assetBaseURL: root
        )
        XCTAssertTrue(html.contains("Image not found: Gone"))
    }

    func testUnicodeFileNameWithASpaceStillRenders() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let note = root.appendingPathComponent("ملاحظة.md")
        try "".write(to: note, atomically: true, encoding: .utf8)
        let source = try writePNG(named: "صورة كبيرة.png", in: root)

        let asset = try AttachmentStore.storeImage(at: source, forNoteAt: note)
        XCTAssertEqual(asset.relativePath, ".ملاحظة.assets/صورة-كبيرة.png")

        let preview = MarkdownPreviewContent.make(
            source: "![صورة](\(asset.relativePath))",
            baseFont: .systemFont(ofSize: 13),
            linkColor: .linkColor,
            assetBaseURL: root
        )
        XCTAssertNotNil(preview.attributedString.attribute(.attachment,
                                                           at: 0,
                                                           effectiveRange: nil))
    }

    func testAssetsFolderStaysHiddenFromTheLibrary() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let noteURL = try XCTUnwrap(document.fileURL)
        let source = try writePNG(named: "Photo.png", in: root)

        _ = try AttachmentStore.storeImage(at: source, forNoteAt: noteURL)

        XCTAssertEqual(store.library.noteFiles().count, 1)
        XCTAssertEqual(store.library.noteFiles().first?.lastPathComponent,
                       noteURL.lastPathComponent)
        XCTAssertTrue(store.library.folders().isEmpty)
        XCTAssertFalse(store.library.noteFiles().contains {
            $0.path.contains(".assets")
        })
    }

    func testDroppingAtAnIndexSplitsTheParagraph() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        let textView = attachEditor(to: store, text: "First\n\nSecond")

        XCTAssertTrue(store.editor.insertImageMarkdown(alt: "Drop",
                                                       path: "x.png",
                                                       at: 7))

        XCTAssertEqual(textView.string, "First\n\n![Drop](x.png)\n\nSecond")
    }

    // MARK: - Helpers

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("vnotes-feature-\(UUID().uuidString)",
                                    isDirectory: true)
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

    private func writePNG(named name: String, in root: URL) throws -> URL {
        let url = root.appendingPathComponent(name)
        try makePNGData().write(to: url)
        return url
    }

    private func makePNGData() throws -> Data {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil,
                                                    pixelsWide: 16,
                                                    pixelsHigh: 8,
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
