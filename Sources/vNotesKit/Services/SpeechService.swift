import Foundation
import Combine
import AVFoundation

/// A number shared between the download thread and the main actor.
///
/// The download's progress callback cannot touch the main actor, so it writes
/// here and the main actor reads.
private final class ProgressBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Double = 0

    var value: Double {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func set(_ newValue: Double) {
        lock.lock()
        stored = newValue
        lock.unlock()
    }
}

/// Tracks the audio that was handed to the player and settles once all of it
/// has played.
///
/// `AVAudioPlayerNode.isPlaying` stays true after the queue drains, so the end
/// of the speech cannot be polled from the player. This counts the buffers
/// instead: each one is expected before it is scheduled and reported when it
/// has been heard.
private final class PlaybackEnd: @unchecked Sendable {
    private let lock = NSLock()
    private var pending = 0
    private var adding = true
    private var settled = false
    private var waiter: CheckedContinuation<Void, Never>?

    /// Notes that one more buffer is on its way to the player.
    func expect() {
        lock.lock()
        pending += 1
        lock.unlock()
    }

    /// Notes that one buffer has been heard.
    func complete() {
        lock.lock()
        pending -= 1
        let continuation = (!adding && pending <= 0) ? takeWaiter() : nil
        lock.unlock()
        continuation?.resume()
    }

    /// Notes that no more buffers will be scheduled.
    func finishAdding() {
        lock.lock()
        adding = false
        let continuation = pending <= 0 ? takeWaiter() : nil
        lock.unlock()
        continuation?.resume()
    }

    /// Waits until every scheduled buffer has been heard, or the task is
    /// cancelled.
    func wait() async {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                lock.lock()
                if settled {
                    lock.unlock()
                    continuation.resume()
                } else {
                    waiter = continuation
                    lock.unlock()
                }
            }
        } onCancel: {
            self.cancel()
        }
    }

    private func cancel() {
        lock.lock()
        let continuation = takeWaiter()
        lock.unlock()
        continuation?.resume()
    }

    /// Marks the playback settled and returns the continuation to wake.
    private func takeWaiter() -> CheckedContinuation<Void, Never>? {
        guard !settled else { return nil }
        settled = true
        let continuation = waiter
        waiter = nil
        return continuation
    }
}

/// Reads the current note out loud with a neural voice.
///
/// The engine is Kokoro-82M running on CoreML. The models are downloaded on
/// demand from Settings, so the app ships without them and stays small.
///
/// Synthesis runs off the main thread. The first run loads and warms up the
/// CoreML models, which takes a few seconds.
@MainActor
public final class SpeechService: ObservableObject {
    public static let shared = SpeechService()

    /// What the service is doing right now.
    public enum State: Equatable {
        /// The models are not downloaded yet.
        case notInstalled
        /// The models are downloading. The value runs from 0 to 1.
        case downloading(progress: Double)
        /// The models are on disk and the engine is loading.
        case preparing
        /// Speech is playing.
        case speaking
        /// The service is idle and ready.
        case ready
        /// Something went wrong.
        case failed(String)
    }

    @Published public private(set) var state: State = .notInstalled
    @Published public private(set) var isSpeaking = false

    /// The note the speech came from, so the sidebar can mark the note that is
    /// being read. Nil when the speech was not started from a note.
    @Published public private(set) var speakingNoteURL: URL?

    private var downloadTask: Task<Void, Never>?
    private var playbackTask: Task<Void, Never>?
    private var audioEngine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?

    /// The directory the models live in. It sits in Application Support, so
    /// the app never carries the model in its bundle.
    public var modelDirectory: URL {
        KokoroBridge.defaultModelDirectory
    }

    /// Whether the models are on disk.
    public var isInstalled: Bool {
        KokoroBridge.modelsInstalled(at: modelDirectory)
    }

    private init() {
        state = isInstalled ? .ready : .notInstalled
    }

    /// Brings `state` back in line with what is on disk.
    public func refreshState() {
        switch state {
        case .downloading, .preparing, .speaking:
            return
        default:
            state = isInstalled ? .ready : .notInstalled
        }
    }

    // MARK: - Download

    /// Downloads the models. `state` reports the progress.
    public func downloadModels() {
        guard !isDownloading else { return }
        state = .downloading(progress: 0)

        let directory = modelDirectory
        // The download runs off the main thread. Its progress callback cannot
        // touch the main actor, so it hands the value to a small box that the
        // main actor can read.
        downloadTask = Task { [weak self] in
            let progress = ProgressBox()
            let reporter = Task { @MainActor [weak self] in
                while let self, !Task.isCancelled {
                    self.state = .downloading(progress: progress.value)
                    try? await Task.sleep(for: .milliseconds(200))
                }
            }

            do {
                try await KokoroBridge.downloadModels(to: directory) { value in
                    progress.set(value)
                }
                reporter.cancel()
                self?.state = .ready
            } catch {
                reporter.cancel()
                self?.state = .failed(
                    "Could not download the voice model: \(error.localizedDescription)")
            }
        }
    }

    /// Whether a download is running.
    public var isDownloading: Bool {
        if case .downloading = state { return true }
        return false
    }

    /// Removes the downloaded models and frees the memory they use.
    public func removeModels() {
        stop()
        downloadTask?.cancel()
        downloadTask = nil
        let directory = modelDirectory
        try? FileManager.default.removeItem(at: directory)
        state = .notInstalled
    }

    // MARK: - Speaking

    /// Reads `text` aloud with `voice`. Calling this while already speaking
    /// stops the current speech and starts the new one.
    ///
    /// - Parameters:
    ///   - text: the prose to read. Markdown syntax should already be gone.
    ///   - voice: the Kokoro voice identifier, for example `af_heart`.
    ///   - speed: 0.5 to 2.0, where 1.0 is the natural pace.
    ///   - noteURL: the note the text came from, so the sidebar can mark it.
    public func speak(_ text: String, voice: String, speed: Float = 1.0, noteURL: URL? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        stop()

        guard isInstalled else {
            state = .notInstalled
            return
        }

        speakingNoteURL = noteURL
        state = .speaking
        isSpeaking = true

        playbackTask = Task { [weak self] in
            await self?.streamSpeech(text: trimmed, voice: voice, speed: speed)
        }
    }

    /// Synthesizes and plays the text, chunk by chunk. The first audio plays
    /// while the rest is still being made.
    private func streamSpeech(text: String, voice: String, speed: Float) async {
        let node = AVAudioPlayerNode()
        let audio = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!

        audio.attach(node)
        audio.connect(node, to: audio.mainMixerNode, format: format)
        do {
            try audio.start()
        } catch {
            state = .failed("Could not start audio: \(error.localizedDescription)")
            return
        }
        audioEngine = audio
        playerNode = node
        node.play()

        let playback = PlaybackEnd()
        var failed = false
        do {
            let stream = KokoroBridge.stream(text: text,
                                             voice: voice,
                                             speed: speed,
                                             modelDirectory: modelDirectory)
            for try await samples in stream {
                if Task.isCancelled { break }
                guard let buffer = Self.makeBuffer(from: samples, format: format) else { continue }
                playback.expect()
                node.scheduleBuffer(buffer,
                                    at: nil,
                                    options: [],
                                    completionCallbackType: .dataPlayedBack) { _ in
                    playback.complete()
                }
            }
        } catch {
            if !Task.isCancelled {
                state = .failed("Could not read the note: \(error.localizedDescription)")
                failed = true
            }
        }

        // Wait for the queued audio to finish before tearing the engine down.
        playback.finishAdding()
        if !failed {
            await playback.wait()
        }

        node.stop()
        audio.stop()
        audioEngine = nil
        playerNode = nil
        if !failed, !Task.isCancelled {
            finishSpeaking()
        }
    }

    /// Turns float samples into a buffer the player can take.
    private static func makeBuffer(from samples: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard !samples.isEmpty else { return nil }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                           frameCapacity: AVAudioFrameCount(samples.count)) else {
            return nil
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { source in
            guard let destination = buffer.floatChannelData?[0], let base = source.baseAddress else { return }
            destination.update(from: base, count: samples.count)
        }
        return buffer
    }

    /// Stops the speech and returns to the ready state.
    public func stop() {
        playbackTask?.cancel()
        playbackTask = nil
        playerNode?.stop()
        playerNode = nil
        audioEngine?.stop()
        audioEngine = nil
        if isSpeaking {
            finishSpeaking()
        }
    }

    private func finishSpeaking() {
        isSpeaking = false
        speakingNoteURL = nil
        if isInstalled {
            state = .ready
        }
    }
}
