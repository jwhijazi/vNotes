import Foundation
import CryptoKit
import PhononTTS
import ZIPFoundation

/// The one loaded Phonon engine.
///
/// Loading compiles and reads the CoreML models, which takes much longer than
/// speaking, so the engine stays alive between utterances. The key includes
/// the bundle's `built` stamp, so reinstalling a model reloads it.
actor PhononEngineCache {
    static let shared = PhononEngineCache()

    private var loadedEngine: Phonon?
    private var key: String?

    func engine(at directory: URL, languageCode: String) async throws -> Phonon {
        let newKey = "\(directory.path)|\(languageCode)|\(PhononBridge.bundleBuilt(at: directory) ?? 0)"
        if let loadedEngine, key == newKey {
            return loadedEngine
        }
        guard let language = PhononTTS.Language(rawValue: languageCode) else {
            throw PhononError(description: "Unsupported language: \(languageCode)")
        }
        let loaded = try await Phonon.load(models: directory, language: language)
        loadedEngine = loaded
        key = newKey
        return loaded
    }

    func clear() {
        loadedEngine = nil
        key = nil
    }
}

/// A thin bridge to the Phonon CoreML engine.
///
/// The rest of vNotes never imports `PhononTTS`. This file also installs the
/// zip bundles hosted on the vNotes release, verifies their checksum, and
/// reads the voice names out of `bundle.json` without loading the model.
public enum PhononBridge {
    /// Whether a complete bundle is installed at `directory`.
    public static func modelsInstalled(at directory: URL) -> Bool {
        PhononModels.isInstalled(at: directory)
    }

    /// The voices the installed bundle offers, in the order the exporter wrote
    /// them. Empty when the bundle is missing or unreadable.
    public static func availableVoices(at directory: URL) -> [SpeechVoice] {
        guard let info = bundleInfo(at: directory) else { return [] }
        return info.voices.map(SpeechVoice.phononVoice(id:))
    }

    /// The export timestamp of the installed bundle, used to reload the engine
    /// when a newer bundle replaces the old one.
    static func bundleBuilt(at directory: URL) -> Int? {
        bundleInfo(at: directory)?.built
    }

    /// Downloads `url`, checks its SHA-256, unpacks it, and installs the bundle
    /// at `directory`.
    public static func download(from url: URL,
                                sha256 checksum: String,
                                to directory: URL,
                                progress: (@Sendable (Double) -> Void)? = nil) async throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory
            .appendingPathComponent("vNotesPhonon-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let delegate = DownloadProgressDelegate(progress: progress)
        let (downloaded, response) = try await URLSession.shared.download(
            for: URLRequest(url: url),
            delegate: delegate
        )
        if let http = response as? HTTPURLResponse,
           !(200..<300).contains(http.statusCode) {
            throw SpeechModelError.badResponse(http.statusCode)
        }

        let zipURL = temp.appendingPathComponent("model.zip")
        try fm.moveItem(at: downloaded, to: zipURL)

        guard try sha256(of: zipURL) == checksum.lowercased() else {
            throw SpeechModelError.checksumMismatch
        }

        let unpacked = temp.appendingPathComponent("unpacked", isDirectory: true)
        try fm.createDirectory(at: unpacked, withIntermediateDirectories: true)
        do {
            // The voice files carry UTF-8 names like `fr-FR · Coralie`. The
            // archive does not always set the UTF-8 flag, so tell ZIPFoundation
            // how to decode them instead of falling back to CP437.
            try fm.unzipItem(at: zipURL, to: unpacked, pathEncoding: .utf8)
        } catch {
            throw SpeechModelError.unpackFailed
        }

        do {
            try PhononModels.install(bundled: unpacked, to: directory)
        } catch {
            throw SpeechModelError.unpackFailed
        }
    }

    /// Streams `text` with `voice`, normalized as `language`.
    public static func stream(text: String,
                              voice: String,
                              language: String,
                              directory: URL) -> AsyncThrowingStream<[Float], Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let engine = try await PhononEngineCache.shared.engine(
                        at: directory,
                        languageCode: language
                    )
                    if engine.voice != voice {
                        try await engine.setVoice(voice)
                    }
                    for try await chunk in engine.stream(text) {
                        if Task.isCancelled { break }
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: - Bundle metadata

    private struct BundleInfo: Decodable {
        let built: Int?
        let voices: [String]
    }

    private static func bundleInfo(at directory: URL) -> BundleInfo? {
        let url = directory.appendingPathComponent("bundle.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(BundleInfo.self, from: data)
    }

    private static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// Reports how much of the model zip has arrived.
///
/// URLSession calls this on its own queue. The only stored value is an
/// immutable `@Sendable` closure, so the unchecked conformance is safe.
private final class DownloadProgressDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let report: @Sendable (Double) -> Void

    init(progress: (@Sendable (Double) -> Void)?) {
        self.report = progress ?? { _ in }
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        report(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {}
}
