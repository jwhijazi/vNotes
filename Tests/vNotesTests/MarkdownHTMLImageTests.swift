import AppKit
import XCTest
@testable import vNotesKit

@MainActor
final class MarkdownHTMLImageTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("vnotes-html-images-\(UUID().uuidString)",
                                    isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        if let root { try? FileManager.default.removeItem(at: root) }
    }

    func testLocalImageBecomesEmbeddedDataURI() throws {
        let asset = try makeAsset(named: "Photo.png")

        let html = render("![A photo](\(asset.relativePath))")

        XCTAssertTrue(html.contains("<img src=\"data:image/png;base64,"))
        XCTAssertTrue(html.contains("alt=\"A photo\""))
        XCTAssertFalse(html.contains(".assets/"))
        XCTAssertFalse(html.contains("!["))
    }

    func testMissingImageFallsBackToAltText() {
        let html = render("![Gone](nope.png)")

        XCTAssertFalse(html.contains("<img"))
        XCTAssertTrue(html.contains("Image not found: Gone"))
        XCTAssertTrue(html.contains("class=\"image-placeholder\""))
    }

    func testRemoteImageStaysText() {
        let html = render("![Remote](https://example.com/a.png)")

        XCTAssertFalse(html.contains("<img"))
        XCTAssertTrue(html.contains(
            "<a class=\"image-placeholder\" href=\"https://example.com/a.png\">Remote image: Remote</a>"
        ))
    }

    func testCorruptImageFallsBackToPlaceholder() throws {
        let note = root.appendingPathComponent("Note.md")
        try "".write(to: note, atomically: true, encoding: .utf8)
        let bad = root.appendingPathComponent("bad.png")
        try Data("not an image".utf8).write(to: bad)
        let asset = try AttachmentStore.storeImage(at: bad, forNoteAt: note)

        let html = render("![Broken](\(asset.relativePath))")

        XCTAssertFalse(html.contains("<img"))
        XCTAssertTrue(html.contains("Image can&#39;t be opened: Broken"))
    }

    func testExportWritesTheEmbeddedImage() throws {
        let note = root.appendingPathComponent("Note.md")
        try "body".write(to: note, atomically: true, encoding: .utf8)
        let asset = try makeAsset(named: "Photo.png")
        let destination = root.appendingPathComponent("Note.html")
        let style = NoteExportStyle(baseFont: .systemFont(ofSize: 13),
                                    contentWidth: ReadingWidth.comfortablePointWidth)

        try NoteExporter.write(content: "![A photo](\(asset.relativePath))",
                               title: "Note",
                               format: .html,
                               to: destination,
                               style: style,
                               assetBaseURL: root)

        let html = try String(contentsOf: destination, encoding: .utf8)
        XCTAssertTrue(html.contains("<img src=\"data:image/png;base64,"))
        XCTAssertTrue(html.contains("alt=\"A photo\""))
    }

    private func render(_ source: String) -> String {
        MarkdownHTMLRenderer.render(source,
                                    title: "Note",
                                    baseFont: .systemFont(ofSize: 13),
                                    contentWidth: ReadingWidth.comfortablePointWidth,
                                    linkColor: .linkColor,
                                    assetBaseURL: root)
    }

    private func makeAsset(named name: String) throws -> NoteAsset {
        let note = root.appendingPathComponent("Note.md")
        if !FileManager.default.fileExists(atPath: note.path) {
            try "".write(to: note, atomically: true, encoding: .utf8)
        }
        let source = root.appendingPathComponent(name)
        try makePNGData().write(to: source)
        return try AttachmentStore.storeImage(at: source, forNoteAt: note)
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
