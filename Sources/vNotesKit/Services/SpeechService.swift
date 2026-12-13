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
/// Kokoro-82M and Phonon 40M both run on CoreML. Kokoro is the English
/// default; Phonon adds French, German, Spanish, Portuguese, and Arabic. The
/// models are downloaded on demand from Settings, so the app ships without
/// them and stays small.
///
/// Synthesis runs off the main thread. The first Phonon run compiles its CoreML
/// models, which takes longer than later loads.
@MainActor
public final class SpeechService: ObservableObject {
    public static let shared = SpeechService()

    /// What the service is doing with the active model right now.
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

    /// The model `state` describes.
    @Published public private(set) var activeModelID: String?

    private var downloadTask: Task<Void, Never>?
    private var playbackTask: Task<Void, Never>?
    private var audioEngine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?

    /// Disk checks and `bundle.json` reads are cached. The toolbar reads
    /// `isInstalled` and the voice list while the person types, so this keeps
    /// the editor from touching the model directory on every keystroke.
    private var installedCache: [String: Bool] = [:]
    private var voiceCache: [String: [SpeechVoice]] = [:]

    private init() {
        refreshState(for: Preferences.shared.selectedSpeechModel)
    }

    // MARK: - Models

    /// Whether `model` is on disk.
    public func isInstalled(_ model: SpeechModel) -> Bool {
        if let cached = installedCache[model.id] {
            return cached
        }
        let installed: Bool
        switch model.engine {
        case .kokoro:
            installed = KokoroBridge.modelsInstalled(at: model.directory)
        case .phonon:
            installed = PhononBridge.modelsInstalled(at: model.directory)
        }
        installedCache[model.id] = installed
        return installed
    }

    /// The voices `model` can read with. Phonon voices live in the model
    /// bundle, so the list is empty until it is downloaded.
    public func voices(for model: SpeechModel) -> [SpeechVoice] {
        if let cached = voiceCache[model.id] {
            return cached
        }
        let voices: [SpeechVoice]
        switch model.engine {
        case .kokoro:
            voices = SpeechVoiceCatalog.all
        case .phonon:
            voices = PhononBridge.availableVoices(at: model.directory)
        }
        voiceCache[model.id] = voices
        return voices
    }

    /// The best voice for `language`, falling back to the first one when the
    /// saved voice belongs to another model or language.
    public func effectiveVoice(for model: SpeechModel,
                               language: String,
                               preferred: String) -> String {
        let voices = voices(for: model).filter { $0.languageCode == language }
        if voices.contains(where: { $0.id == preferred }) {
            return preferred
        }
        return voices.first?.id ?? ""
    }

    /// The bytes `model` occupies on disk, or 0 when it is not installed.
    public func modelSize(_ model: SpeechModel) -> Int64 {
        let url = model.directory
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            let values = try? file.resourceValues(forKeys: [.fileSizeKey])
            total += Int64(values?.fileSize ?? 0)
        }
        return total
    }

    /// Brings `state` back in line with what is on disk for `model`.
    public func refreshState(for model: SpeechModel) {
        installedCache[model.id] = nil
        voiceCache[model.id] = nil
        if activeModelID != model.id {
            activeModelID = model.id
            state = isInstalled(model) ? .ready : .notInstalled
            return
        }
        switch state {
        case .downloading, .preparing, .speaking:
            return
        default:
            state = isInstalled(model) ? .ready : .notInstalled
        }
    }

    // MARK: - Download

    /// Downloads `model`. `state` reports the progress.
    public func download(_ model: SpeechModel) {
        guard !isDownloading else { return }
        activeModelID = model.id
        state = .downloading(progress: 0)

        let directory = model.directory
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
                switch model.engine {
                case .kokoro:
                    try await KokoroBridge.downloadModels(to: directory) { value in
                        progress.set(value)
                    }
                case .phonon:
                    guard let url = model.downloadURL,
                          let checksum = model.downloadSHA256 else {
                        throw SpeechModelError.missingDownload
                    }
                    try await PhononBridge.download(from: url,
                                                     sha256: checksum,
                                                     to: directory) { value in
                        progress.set(value)
                    }
                }
                reporter.cancel()
                self?.installedCache[model.id] = nil
                self?.voiceCache[model.id] = nil
                self?.state = .ready
            } catch {
                reporter.cancel()
                self?.state = .failed(
                    "Could not download \(model.name): \(error.localizedDescription)")
            }
        }
    }

    /// Whether a download is running.
    public var isDownloading: Bool {
        if case .downloading = state { return true }
        return false
    }

    /// Removes the downloaded model and frees the memory it uses.
    public func remove(_ model: SpeechModel) {
        stop()
        downloadTask?.cancel()
        downloadTask = nil
        try? FileManager.default.removeItem(at: model.directory)
        installedCache[model.id] = nil
        voiceCache[model.id] = nil
        if model.engine == .phonon {
            Task { await PhononEngineCache.shared.clear() }
        }
        if activeModelID == model.id {
            state = .notInstalled
        }
    }

    // MARK: - Speaking

    /// Reads `text` aloud with `voice`. Calling this while already speaking
    /// stops the current speech and starts the new one.
    ///
    /// - Parameters:
    ///   - text: the prose to read. Markdown syntax should already be gone.
    ///   - model: the voice model that supplies the engine and the voices.
    ///   - voice: the voice identifier. Kokoro uses names like `af_heart`;
    ///     Phonon uses the bundle's voice names, like `fr-FR · Coralie`.
    ///   - language: the language code Phonon normalizes text for, such as
    ///     `fr`. Kokoro ignores it.
    ///   - speed: 0.5 to 2.0, where 1.0 is the natural pace. Kokoro only.
    ///   - noteURL: the note the text came from, so the sidebar can mark it.
    public func speak(_ text: String,
                      model: SpeechModel,
                      voice: String,
                      language: String,
                      speed: Float = 1.0,
                      noteURL: URL? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !voice.isEmpty else { return }

        stop()

        guard isInstalled(model) else {
            activeModelID = model.id
            state = .notInstalled
            return
        }

        activeModelID = model.id
        speakingNoteURL = noteURL
        state = .speaking
        isSpeaking = true

        playbackTask = Task { [weak self] in
            await self?.streamSpeech(text: trimmed,
                                     model: model,
                                     voice: voice,
                                     language: language,
                                     speed: speed)
        }
    }

    /// Synthesizes and plays the text, chunk by chunk. The first audio plays
    /// while the rest is still being made.
    private func streamSpeech(text: String,
                              model: SpeechModel,
                              voice: String,
                              language: String,
                              speed: Float) async {
        let node = AVAudioPlayerNode()
        let audio = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!

        audio.attach(node)
        audio.connect(node, to: audio.mainMixerNode, format: format)
        do {
            try audio.start()
        } catch {
            isSpeaking = false
            speakingNoteURL = nil
            state = .failed("Could not start audio: \(error.localizedDescription)")
            return
        }
        audioEngine = audio
        playerNode = node
        node.play()

        let playback = PlaybackEnd()
        var failed = false
        do {
            let stream: AsyncThrowingStream<[Float], Error>
            switch model.engine {
            case .kokoro:
                stream = KokoroBridge.stream(text: text,
                                             voice: voice,
                                             speed: speed,
                                             modelDirectory: model.directory)
            case .phonon:
                stream = PhononBridge.stream(text: text,
                                             voice: voice,
                                             language: language,
                                             directory: model.directory)
            }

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
        if failed {
            // Keep the failure in Settings, but do not leave the toolbar stuck
            // in its speaking state.
            isSpeaking = false
            speakingNoteURL = nil
        } else if !Task.isCancelled {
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
        if let model = activeModel {
            state = isInstalled(model) ? .ready : .notInstalled
        } else {
            state = .notInstalled
        }
    }

    private var activeModel: SpeechModel? {
        activeModelID.flatMap { SpeechModelCatalog.model(id: $0) }
    }
}
