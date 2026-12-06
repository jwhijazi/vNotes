import AppKit
import XCTest
@testable import vNotesKit

final class MarkdownImageTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("vnotes-images-\(UUID().uuidString)",
                                    isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let root { try? FileManager.default.removeItem(at: root) }
    }

    func testLocalImageRendersAttachment() throws {
        let note = root.appendingPathComponent("Note.md")
        try "".write(to: note, atomically: true, encoding: .utf8)
        let source = try makePNG(named: "Photo.png")
        let asset = try AttachmentStore.storeImage(at: source, forNoteAt: note)

        let rendered = MarkdownRenderer.render("![A photo](\(asset.relativePath))",
                                               baseFont: .systemFont(ofSize: 13),
                                               assetBaseURL: root)

        XCTAssertTrue(rendered.string.contains("\u{FFFC}"))
        let value = rendered.attribute(.attachment, at: 0, effectiveRange: nil)
        let attachment = try XCTUnwrap(value as? NSTextAttachment)
        XCTAssertLessThanOrEqual(attachment.bounds.width, 640)
        XCTAssertGreaterThan(attachment.bounds.height, 0)
    }

    func testImageCarriesAltForVoiceOverAndPreviewMenu() throws {
        let note = root.appendingPathComponent("Note.md")
        try "".write(to: note, atomically: true, encoding: .utf8)
        let source = try makePNG(named: "Photo.png")
        let asset = try AttachmentStore.storeImage(at: source, forNoteAt: note)

        let rendered = MarkdownRenderer.render("![A photo](\(asset.relativePath))",
                                               baseFont: .systemFont(ofSize: 13),
                                               assetBaseURL: root)

        let attachment = try XCTUnwrap(
            rendered.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment
        )
        XCTAssertEqual(attachment.image?.accessibilityDescription, "A photo")
        let path = rendered.attribute(.vNotesImagePath,
                                     at: 0,
                                     effectiveRange: nil) as? String
        XCTAssertEqual(path, asset.url.path)
    }

    func testLargeImageIsScaledToMaxWidth() throws {
        let note = root.appendingPathComponent("Note.md")
        try "".write(to: note, atomically: true, encoding: .utf8)
        let source = try makePNG(named: "Wide.png", width: 2000, height: 500)
        let asset = try AttachmentStore.storeImage(at: source, forNoteAt: note)

        let rendered = MarkdownRenderer.render("![Wide](\(asset.relativePath))",
                                               baseFont: .systemFont(ofSize: 13),
                                               assetBaseURL: root,
                                               imageMaxWidth: 400)

        let value = rendered.attribute(.attachment, at: 0, effectiveRange: nil)
        let attachment = try XCTUnwrap(value as? NSTextAttachment)
        XCTAssertEqual(attachment.bounds.width, 400, accuracy: 0.5)
        XCTAssertEqual(attachment.bounds.height, 100, accuracy: 0.5)
    }

    func testMissingImageOffersLocateLink() throws {
        let source = "![Gone](.Note.assets/gone.png)"
        let rendered = MarkdownRenderer.render(source,
                                               baseFont: .systemFont(ofSize: 13),
                                               assetBaseURL: root)

        XCTAssertTrue(rendered.string.contains("Image not found: Gone"))
        XCTAssertTrue(rendered.string.contains("Locate file…"))
        let link = try XCTUnwrap(rendered.attribute(.link,
                                                    at: 0,
                                                    effectiveRange: nil) as? URL)
        XCTAssertEqual(link.scheme, MarkdownImage.locateScheme)
        let request = try XCTUnwrap(MarkdownImage.locateRequest(from: link))
        XCTAssertEqual(request.path, ".Note.assets/gone.png")
        XCTAssertEqual(request.alt, "Gone")
    }

    func testUnreadableImageSaysItCannotOpen() throws {
        let note = root.appendingPathComponent("Note.md")
        try "".write(to: note, atomically: true, encoding: .utf8)
        let bad = root.appendingPathComponent("bad.png")
        try Data("not an image".utf8).write(to: bad)
        let asset = try AttachmentStore.storeImage(at: bad, forNoteAt: note)

        let rendered = MarkdownRenderer.render("![Broken](\(asset.relativePath))",
                                               baseFont: .systemFont(ofSize: 13),
                                               assetBaseURL: root)

        XCTAssertTrue(rendered.string.contains("Image can't be opened: Broken"))
        XCTAssertNil(rendered.attribute(.link, at: 0, effectiveRange: nil))
    }

    func testMissingImageFallsBackToAltText() {
        let rendered = MarkdownRenderer.render("![Missing picture](gone.png)",
                                               baseFont: .systemFont(ofSize: 13),
                                               assetBaseURL: root)

        XCTAssertTrue(rendered.string.contains("Missing picture"))
        XCTAssertTrue(rendered.string.contains("Image not found"))
        XCTAssertNil(rendered.attribute(.attachment, at: 0, effectiveRange: nil))
    }

    func testRemoteImageStaysText() {
        let rendered = MarkdownRenderer.render("![Remote](https://example.com/a.png)",
                                               baseFont: .systemFont(ofSize: 13),
                                               assetBaseURL: root)

        XCTAssertTrue(rendered.string.contains("Remote"))
        XCTAssertTrue(rendered.string.contains("Remote image"))
        XCTAssertFalse(rendered.string.contains("\u{FFFC}"))
    }

    func testImageLinkStaysOneMarker() throws {
        let note = root.appendingPathComponent("Note.md")
        try "".write(to: note, atomically: true, encoding: .utf8)
        let source = try makePNG(named: "Photo.png")
        let asset = try AttachmentStore.storeImage(at: source, forNoteAt: note)

        let rendered = MarkdownRenderer.render("before ![Photo](\(asset.relativePath)) after",
                                               baseFont: .systemFont(ofSize: 13),
                                               assetBaseURL: root)

        XCTAssertFalse(rendered.string.contains("!["))
        XCTAssertFalse(rendered.string.contains(".assets/"))
        XCTAssertTrue(rendered.string.contains("before"))
        XCTAssertTrue(rendered.string.contains("after"))
    }

    private func makePNG(named name: String,
                         width: Int = 8,
                         height: Int = 4) throws -> URL {
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil,
                                                 pixelsWide: width,
                                                 pixelsHigh: height,
                                                 bitsPerSample: 8,
                                                 samplesPerPixel: 4,
                                                 hasAlpha: true,
                                                 isPlanar: false,
                                                 colorSpaceName: .deviceRGB,
                                                 bytesPerRow: 0,
                                                 bitsPerPixel: 0))
        let url = root.appendingPathComponent(name)
        let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try data.write(to: url)
        return url
    }
}
