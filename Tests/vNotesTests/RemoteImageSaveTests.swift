import AppKit
import XCTest
@testable import vNotesKit

@MainActor
final class RemoteImageSaveTests: XCTestCase {
    private let remoteURL = URL(string: "https://example.com/photo.png")!

    func testInsertNetworkImageStoresAndInserts() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let textView = attachEditor(to: store)
        let png = try makePNGData()
        store.fetchRemoteImage = { _ in (png, "image/png") }
        let url = URL(string: "https://example.com/my%20photo.png")!

        await store.insertRemoteImage(url: url, in: document)

        let noteURL = try XCTUnwrap(document.fileURL)
        let asset = AttachmentStore.assetsDirectory(forNoteAt: noteURL)
            .appendingPathComponent("my-photo.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: asset.path))
        XCTAssertTrue(textView.string.contains("![my photo]("))
        XCTAssertTrue(textView.string.contains("/my-photo.png"))
        XCTAssertTrue(textView.string.contains("https://") == false)
        XCTAssertNil(store.errorMessage)
    }

    func testInsertNetworkImageRejectsHTTPWithoutFetching() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let textView = attachEditor(to: store)
        var didFetch = false
        store.fetchRemoteImage = { _ in
            didFetch = true
            return (Data(), "image/png")
        }

        await store.insertRemoteImage(url: URL(string: "http://example.com/a.png")!,
                                      in: document)

        XCTAssertFalse(didFetch)
        XCTAssertTrue(textView.string.isEmpty)
        XCTAssertNotNil(store.errorMessage)
    }

    func testNetworkInsertUsesTheDescription() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let textView = attachEditor(to: store)
        let png = try makePNGData()
        store.fetchRemoteImage = { _ in (png, "image/png") }

        await store.insertRemoteImage(url: URL(string: "https://example.com/a.png")!,
                                      in: document,
                                      alt: "Blue sky")

        let noteURL = try XCTUnwrap(document.fileURL)
        let asset = AttachmentStore.assetsDirectory(forNoteAt: noteURL)
            .appendingPathComponent("Blue-sky.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: asset.path))
        XCTAssertTrue(textView.string.contains("![Blue sky]("))
    }

    func testRemoteSaveCanBeUndone() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let original = "![Remote](\(remoteURL.absoluteString))\n"
        document.content = original
        store.save(document)
        let png = try makePNGData()
        store.fetchRemoteImage = { _ in (png, "image/png") }

        store.undoManager.beginUndoGrouping()
        await store.saveRemoteImage(remoteURL, alt: "Remote", in: document)
        store.undoManager.endUndoGrouping()

        XCTAssertFalse(document.content.contains("https://example.com"))
        XCTAssertTrue(store.undoManager.canUndo)
        store.undoManager.undo()
        XCTAssertEqual(document.content, original)
        store.undoManager.redo()
        XCTAssertFalse(document.content.contains("https://example.com"))
        store.save(document)
    }

    func testRemotePlaceholderHasAHoverHint() {
        let textView = LinkPreviewTextView(frame: NSRect(x: 0, y: 0, width: 320, height: 200))
        let rendered = MarkdownRenderer.render("![Remote](\(remoteURL.absoluteString))",
                                               baseFont: .systemFont(ofSize: 13))
        textView.textStorage?.setAttributedString(rendered)

        XCTAssertEqual(textView.toolTipText(at: 0),
                       "Click to save beside the note")
    }

    func testSaveStoresTheFileAndRewritesTheLink() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "Intro\n\n![Remote](\(remoteURL.absoluteString))\n"
        store.save(document)
        let png = try makePNGData()
        store.fetchRemoteImage = { _ in (png, "image/png") }

        await store.saveRemoteImage(remoteURL, alt: "Remote", in: document)

        let noteURL = try XCTUnwrap(document.fileURL)
        let folder = AttachmentStore.assetsDirectory(forNoteAt: noteURL).lastPathComponent
        let asset = AttachmentStore.assetsDirectory(forNoteAt: noteURL)
            .appendingPathComponent("Remote.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: asset.path))
        XCTAssertTrue(document.content.contains("![Remote](\(folder)/Remote.png)"))
        XCTAssertFalse(document.content.contains("https://example.com"))
        XCTAssertNil(store.errorMessage)
        store.save(document)
    }

    func testFailedDownloadLeavesTheNoteAlone() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "![Remote](\(remoteURL.absoluteString))\n"
        let before = document.content
        store.fetchRemoteImage = { _ in throw URLError(.notConnectedToInternet) }

        await store.saveRemoteImage(remoteURL, alt: "Remote", in: document)

        XCTAssertEqual(document.content, before)
        XCTAssertNotNil(store.errorMessage)
    }

    func testHTTPIsRejectedWithoutFetching() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        let insecure = URL(string: "http://example.com/photo.png")!
        var didFetch = false
        store.fetchRemoteImage = { _ in
            didFetch = true
            return (Data(), "image/png")
        }

        await store.saveRemoteImage(insecure, alt: "Remote", in: document)

        XCTAssertFalse(didFetch)
        XCTAssertNotNil(store.errorMessage)
    }

    func testInvalidBytesAreRejected() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(library: LibraryStore(rootURL: root))
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = "![Remote](\(remoteURL.absoluteString))\n"
        let before = document.content
        store.fetchRemoteImage = { _ in (Data("not an image".utf8), "image/png") }

        await store.saveRemoteImage(remoteURL, alt: "Remote", in: document)

        XCTAssertEqual(document.content, before)
        XCTAssertNotNil(store.errorMessage)
    }

    func testReplacementLeavesOrdinaryLinksAlone() {
        let text = "![A](\(remoteURL.absoluteString))\n"
            + "[link](\(remoteURL.absoluteString))\n![B](other.png)"

        let result = MarkdownImage.replacingRemoteImageLinks(in: text,
                                                             url: remoteURL,
                                                             with: ".Note.assets/photo.png")

        XCTAssertTrue(result.contains("![A](.Note.assets/photo.png)"))
        XCTAssertTrue(result.contains("[link](https://example.com/photo.png)"))
        XCTAssertTrue(result.contains("![B](other.png)"))
    }

    func testRemotePlaceholderIsAClickableSaveLink() throws {
        let rendered = MarkdownRenderer.render("![Remote](\(remoteURL.absoluteString))",
                                               baseFont: .systemFont(ofSize: 13))
        let link = try XCTUnwrap(rendered.attribute(.link,
                                                    at: 0,
                                                    effectiveRange: nil) as? URL)

        XCTAssertEqual(link.scheme, MarkdownImage.saveScheme)
        let request = try XCTUnwrap(MarkdownImage.saveRequest(from: link))
        XCTAssertEqual(request.url, remoteURL)
        XCTAssertEqual(request.alt, "Remote")
    }

    func testCoordinatorRoutesTheSaveLink() throws {
        let coordinator = MarkdownPreviewTextView.Coordinator()
        var received: (URL, String)?
        coordinator.onSaveRemoteImage = { received = ($0, $1) }
        let link = try XCTUnwrap(MarkdownImage.saveLink(for: remoteURL, alt: "Remote"))

        let handled = coordinator.textView(NSTextView(), clickedOnLink: link, at: 0)

        XCTAssertTrue(handled)
        XCTAssertEqual(received?.0, remoteURL)
        XCTAssertEqual(received?.1, "Remote")
    }

    func testSaveLinkRejectsPlainHTTP() throws {
        let insecure = URL(string: "http://example.com/photo.png")!
        let link = try XCTUnwrap(MarkdownImage.saveLink(for: insecure, alt: "Remote"))

        XCTAssertNil(MarkdownImage.saveRequest(from: link))
    }

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("vnotes-remote-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func attachEditor(to store: NoteStore) -> NoteTextView {
        let textView = NoteTextView(frame: NSRect(x: 0, y: 0, width: 320, height: 200))
        textView.isEditable = true
        textView.allowsUndo = true
        store.editor.attach(textView)
        return textView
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
