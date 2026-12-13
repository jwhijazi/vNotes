import XCTest
@testable import vNotesKit

final class PhononBridgeTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesPhononBridge-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
        directory = nil
    }

    func testMissingBundleHasNoVoices() {
        XCTAssertFalse(PhononBridge.modelsInstalled(at: directory))
        XCTAssertTrue(PhononBridge.availableVoices(at: directory).isEmpty)
        XCTAssertNil(PhononBridge.bundleBuilt(at: directory))
    }

    func testReadsVoicesAndBuiltFromBundle() throws {
        let json = """
        {
          "built": 42,
          "voices": ["fr-FR · Coralie", "ar · Asma"],
          "languages": ["fr", "ar"],
          "files": []
        }
        """
        try json.write(to: directory.appendingPathComponent("bundle.json"),
                       atomically: true,
                       encoding: .utf8)

        XCTAssertTrue(PhononBridge.modelsInstalled(at: directory))
        XCTAssertEqual(PhononBridge.bundleBuilt(at: directory), 42)

        let voices = PhononBridge.availableVoices(at: directory)
        XCTAssertEqual(voices.map(\.id), ["fr-FR · Coralie", "ar · Asma"])
        XCTAssertEqual(voices.map(\.name), ["Coralie", "Asma"])
        XCTAssertEqual(voices.map(\.languageCode), ["fr", "ar"])
    }
}
