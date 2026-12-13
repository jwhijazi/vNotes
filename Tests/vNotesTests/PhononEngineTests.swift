import XCTest
@testable import vNotesKit

/// Drives the Phonon CoreML bundle end to end.
///
/// These tests need an exported bundle on disk, so they are skipped unless
/// `VNOTES_RUN_PHONON_TESTS=1` and `VNOTES_PHONON_MODEL_DIR` point at one.
/// The multilingual bundle is the one used by the app's Settings download.
final class PhononEngineTests: XCTestCase {
    private var modelDirectory: URL!

    override func setUp() async throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["VNOTES_RUN_PHONON_TESTS"] == "1",
            "Set VNOTES_RUN_PHONON_TESTS=1 to run the Phonon engine tests."
        )
        guard let path = ProcessInfo.processInfo.environment["VNOTES_PHONON_MODEL_DIR"] else {
            throw XCTSkip("Set VNOTES_PHONON_MODEL_DIR to an exported Phonon Core ML bundle.")
        }
        modelDirectory = URL(fileURLWithPath: path, isDirectory: true)
    }

    func testReadsTheBundlesVoices() {
        let voices = PhononBridge.availableVoices(at: modelDirectory)
        XCTAssertFalse(voices.isEmpty, "the bundle should list its voices")
    }

    func testSynthesizesFrench() async throws {
        var total = 0
        for try await chunk in PhononBridge.stream(
            text: "Bonjour, ceci est un test de la synthèse vocale.",
            voice: "fr-FR · Coralie",
            language: "fr",
            directory: modelDirectory
        ) {
            total += chunk.count
        }
        XCTAssertGreaterThan(total, 24_000, "the French sample should be over a second")
    }

    func testSynthesizesArabicWhenProvided() async throws {
        guard let path = ProcessInfo.processInfo.environment["VNOTES_PHONON_ARABIC_MODEL_DIR"] else {
            throw XCTSkip("Set VNOTES_PHONON_ARABIC_MODEL_DIR to the Arabic bundle.")
        }
        var total = 0
        for try await chunk in PhononBridge.stream(
            text: "مرحبا، هذا اختبار للصوت العربي.",
            voice: "ar · Asma",
            language: "ar",
            directory: URL(fileURLWithPath: path, isDirectory: true)
        ) {
            total += chunk.count
        }
        XCTAssertGreaterThan(total, 24_000, "the Arabic sample should be over a second")
    }
}
