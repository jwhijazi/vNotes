import AppKit
import AppKit
import ImageIO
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

    func testSmallImageIsCopiedUnchanged() throws {
        let note = try makeNote("Note.md")
        let source = try makePNG(named: "Small.png", width: 8, height: 4)
        let original = try Data(contentsOf: source)

        let asset = try AttachmentStore.storeImage(at: source, forNoteAt: note)

        XCTAssertEqual(try Data(contentsOf: asset.url), original)
        XCTAssertEqual(try pixelSize(of: asset.url), CGSize(width: 8, height: 4))
    }

    func testLargeImageIsScaledDown() throws {
        let note = try makeNote("Note.md")
        let source = try makePNG(named: "Huge.png", width: 3000, height: 1000)

        let asset = try AttachmentStore.storeImage(at: source, forNoteAt: note)

        let size = try pixelSize(of: asset.url)
        XCTAssertEqual(size.width, 2048)
        XCTAssertEqual(Double(size.height), 682.67, accuracy: 1)
        XCTAssertEqual(asset.url.pathExtension, "png")
    }

    func testUppercaseExtensionIsLowercased() throws {
        let note = try makeNote("Note.md")
        let source = try makePNG(named: "Photo.PNG", width: 8, height: 4)

        let asset = try AttachmentStore.storeImage(at: source, forNoteAt: note)

        XCTAssertEqual(asset.url.lastPathComponent, "Photo.png")
    }

    func testCopyAssetsLeavesTheOriginalAndCopiesTheFiles() throws {
        let first = try makeNote("First.md")
        let second = try makeNote("Second.md")
        let source = try makeFile("pic.png")
        let asset = try AttachmentStore.storeImage(at: source, forNoteAt: first)

        let renames = AttachmentStore.copyAssets(fromNoteAt: first, toNoteAt: second)

        XCTAssertTrue(renames.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: asset.url.path))
        let copied = AttachmentStore.assetsDirectory(forNoteAt: second)
            .appendingPathComponent("pic.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: copied.path))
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

    private func makePNG(named name: String,
                         width: Int,
                         height: Int) throws -> URL {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil,
                                                    pixelsWide: width,
                                                    pixelsHigh: height,
                                                    bitsPerSample: 8,
                                                    samplesPerPixel: 4,
                                                    hasAlpha: true,
                                                    isPlanar: false,
                                                    colorSpaceName: .deviceRGB,
                                                    bytesPerRow: 0,
                                                    bitsPerPixel: 0))
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        let url = root.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    private func pixelSize(of url: URL) throws -> CGSize {
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
            as? [CFString: Any]
        let width = try XCTUnwrap(properties?[kCGImagePropertyPixelWidth] as? Int)
        let height = try XCTUnwrap(properties?[kCGImagePropertyPixelHeight] as? Int)
        return CGSize(width: width, height: height)
    }
}
