import XCTest
@testable import vNotesKit

/// Drives the neural speech engine end to end: download the models, load the
/// engine, synthesize speech.
///
/// These tests need the model on disk, so they are skipped unless
/// `VNOTES_RUN_SPEECH_TESTS=1` is set. The model is about 100 MB and the
/// download needs a network connection.
final class SpeechEngineTests: XCTestCase {
    /// A scratch directory, so the test never touches the app's copy.
    private var modelDirectory: URL!

    override func setUp() async throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["VNOTES_RUN_SPEECH_TESTS"] == "1",
            "Set VNOTES_RUN_SPEECH_TESTS=1 to run the speech engine tests. They download about 100 MB."
        )
        modelDirectory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesSpeechTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() async throws {
        if let modelDirectory {
            try? FileManager.default.removeItem(at: modelDirectory)
        }
    }

    func testDownloadsTheModelsAndSynthesizesSpeech() async throws {
        try await KokoroBridge.downloadModels(to: modelDirectory)
        XCTAssertTrue(KokoroBridge.modelsInstalled(at: modelDirectory),
                      "the models should be on disk after the download")

        let samples = try await KokoroBridge.synthesize(
            text: "This is vNotes reading a note out loud.",
            voice: "af_heart",
            modelDirectory: modelDirectory
        )

        XCTAssertGreaterThan(samples.count, 0, "the engine should return audio samples")

        // 24 kHz mono. A sentence of a few seconds is well over this.
        let seconds = Double(samples.count) / 24_000
        XCTAssertGreaterThan(seconds, 0.5, "the audio should be longer than half a second")
    }

    func testSynthesizesDifferentVoices() async throws {
        try await KokoroBridge.downloadModels(to: modelDirectory)

        for voice in ["af_heart", "am_michael", "bf_alice"] {
            let samples = try await KokoroBridge.synthesize(
                text: "Testing the voice.",
                voice: voice,
                modelDirectory: modelDirectory
            )
            XCTAssertGreaterThan(samples.count, 0, "voice \(voice) should produce audio")
        }
    }

    func testStreamsSpeechInChunks() async throws {
        try await KokoroBridge.downloadModels(to: modelDirectory)

        var chunks = 0
        var total = 0
        for try await samples in KokoroBridge.stream(
            text: "Streaming speech starts playing before the whole note is made.",
            voice: "af_heart",
            modelDirectory: modelDirectory
        ) {
            chunks += 1
            total += samples.count
        }

        XCTAssertGreaterThan(chunks, 0, "the stream should produce at least one chunk")
        XCTAssertGreaterThan(total, 24_000, "the stream should produce more than a second of audio")
    }
}
