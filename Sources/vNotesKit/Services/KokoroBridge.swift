import Foundation
import KokoroCoreML

/// A thin bridge to the Kokoro CoreML engine.
///
/// The engine is wrapped here so the rest of vNotes never imports
/// `KokoroCoreML` directly. It also gives the tests a way to drive the
/// engine without going through the UI.
public enum KokoroBridge {
    /// The directory the models are downloaded to.
    public static var defaultModelDirectory: URL {
        KokoroEngine.defaultModelDirectory
    }

    /// Whether the models are on disk at `directory`.
    public static func modelsInstalled(at directory: URL) -> Bool {
        KokoroEngine.isDownloaded(at: directory)
    }

    /// Downloads the models to `directory`.
    ///
    /// - Parameter progress: called with a value from 0 to 1.
    public static func downloadModels(to directory: URL = defaultModelDirectory,
                                     progress: (@Sendable (Double) -> Void)? = nil) async throws {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try KokoroEngine.download(to: directory, progress: progress)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Synthesizes `text` and returns the audio samples at 24 kHz.
    public static func synthesize(text: String,
                                  voice: String,
                                  speed: Float = 1.0,
                                  modelDirectory: URL = defaultModelDirectory) async throws -> [Float] {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let engine = try KokoroEngine(modelDirectory: modelDirectory)
                    let result = try engine.synthesize(text: text, voice: voice, speed: speed)
                    continuation.resume(returning: result.samples)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// A chunk of audio, ready to play.
    public typealias AudioChunk = [Float]

    /// Streams `text` as audio chunks. The first chunk is ready while the rest
    /// is still being made.
    public static func stream(text: String,
                              voice: String,
                              speed: Float = 1.0,
                              modelDirectory: URL = defaultModelDirectory) -> AsyncThrowingStream<AudioChunk, Error> {
        AsyncThrowingStream { continuation in
            let task = Task.detached(priority: .userInitiated) {
                do {
                    let engine = try KokoroEngine(modelDirectory: modelDirectory)
                    let events = try engine.speak(text, voice: voice, speed: speed)
                    for try await event in events {
                        if Task.isCancelled { break }
                        switch event {
                        case .audio(let buffer):
                            guard let channel = buffer.floatChannelData?[0] else { continue }
                            let count = Int(buffer.frameLength)
                            continuation.yield(Array(UnsafeBufferPointer(start: channel, count: count)))
                        case .chunkFailed:
                            continue
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// The voices the engine has on disk.
    public static func availableVoices(modelDirectory: URL = defaultModelDirectory) -> [String] {
        guard let engine = try? KokoroEngine(modelDirectory: modelDirectory) else { return [] }
        return engine.availableVoices
    }
}
