import AppKit
import XCTest
@testable import vNotesKit

final class NoteImageInputTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("vnotes-paste-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let root { try? FileManager.default.removeItem(at: root) }
    }

    func testPNGDataBecomesDataInput() throws {
        let pasteboard = NSPasteboard(name: .init("vnotes.png.\(UUID().uuidString)"))
        pasteboard.clearContents()
        let png = try makePNGData()
        pasteboard.setData(png, forType: .png)

        let inputs = NoteImageInput.inputs(from: pasteboard)

        XCTAssertEqual(inputs.count, 1)
        guard case .data(let data, let ext) = inputs[0] else {
            return XCTFail("Expected image data")
        }
        XCTAssertEqual(data, png)
        XCTAssertEqual(ext, "png")
    }

    func testTIFFDataIsConvertedToPNG() throws {
        let pasteboard = NSPasteboard(name: .init("vnotes.tiff.\(UUID().uuidString)"))
        pasteboard.clearContents()
        let tiff = try XCTUnwrap(makeBitmap().tiffRepresentation)
        pasteboard.setData(tiff, forType: .tiff)

        let inputs = NoteImageInput.inputs(from: pasteboard)

        XCTAssertEqual(inputs.count, 1)
        guard case .data(let data, let ext) = inputs[0] else {
            return XCTFail("Expected image data")
        }
        XCTAssertFalse(data.isEmpty)
        XCTAssertEqual(ext, "png")
    }

    func testImageFileBecomesFileInput() throws {
        let url = root.appendingPathComponent("Photo.png")
        try makePNGData().write(to: url)
        let pasteboard = NSPasteboard(name: .init("vnotes.file.\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.writeObjects([url as NSURL])

        let inputs = NoteImageInput.inputs(from: pasteboard)

        XCTAssertEqual(inputs, [.file(url)])
    }

    func testPlainTextIsIgnored() {
        let pasteboard = NSPasteboard(name: .init("vnotes.text.\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.setString("just words", forType: .string)

        XCTAssertTrue(NoteImageInput.inputs(from: pasteboard).isEmpty)
    }

    private func makeBitmap() -> NSBitmapImageRep {
        NSBitmapImageRep(bitmapDataPlanes: nil,
                         pixelsWide: 4,
                         pixelsHigh: 2,
                         bitsPerSample: 8,
                         samplesPerPixel: 4,
                         hasAlpha: true,
                         isPlanar: false,
                         colorSpaceName: .deviceRGB,
                         bytesPerRow: 0,
                         bitsPerPixel: 0)!
    }

    private func makePNGData() throws -> Data {
        try XCTUnwrap(makeBitmap().representation(using: .png, properties: [:]))
    }
}
