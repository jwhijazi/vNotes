import XCTest
@testable import vNotesKit

/// Exercises the exact path the Settings button uses: download the hosted zip,
/// verify its checksum, unpack it, and install it.
///
/// Skipped unless `VNOTES_RUN_PHONON_DOWNLOAD_TESTS=1`. It downloads about
/// 90 MB, so it is not part of the normal suite.
final class PhononDownloadTests: XCTestCase {
    func testDownloadsAndInstallsTheMultilingualBundle() async throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["VNOTES_RUN_PHONON_DOWNLOAD_TESTS"] == "1",
            "Set VNOTES_RUN_PHONON_DOWNLOAD_TESTS=1 to download the hosted model."
        )
        let model = SpeechModelCatalog.phononMultilingual
        let url = try XCTUnwrap(model.downloadURL)
        let checksum = try XCTUnwrap(model.downloadSHA256)

        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesPhononDownload-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        try await PhononBridge.download(from: url, sha256: checksum, to: directory)

        XCTAssertTrue(PhononBridge.modelsInstalled(at: directory))
        let voices = PhononBridge.availableVoices(at: directory)
        XCTAssertEqual(voices.count, 20)
        XCTAssertTrue(voices.contains { $0.id == "fr-FR · Coralie" })
        XCTAssertTrue(voices.contains { $0.id == "en-US · Zoey" })
    }
}
