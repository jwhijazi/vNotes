import Foundation

/// A saved previous version of a note.
public struct Snapshot: Identifiable, Hashable {
    public let id: URL
    public let url: URL
    public let date: Date
    public let byteCount: Int

    public var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

/// Keeps rolling "previous version" files next to the library.
public enum SnapshotStore {
    public static func directory(for noteID: UUID, in root: URL) -> URL {
        root.appendingPathComponent(noteID.uuidString, isDirectory: true)
    }

    public static func list(for noteID: UUID, in root: URL) -> [Snapshot] {
        let dir = directory(for: noteID, in: root)
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) else {
            return []
        }
        let snapshots = entries.compactMap { url -> Snapshot? in
            guard url.pathExtension == "txt" else { return nil }
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            return Snapshot(id: url, url: url,
                            date: values?.contentModificationDate ?? Date.distantPast,
                            byteCount: values?.fileSize ?? 0)
        }
        return snapshots.sorted { $0.date > $1.date }
    }

    /// Stores `text` as a snapshot, but not more often than `minInterval` seconds.
    @discardableResult
    public static func record(text: String, for noteID: UUID, in root: URL, minInterval: TimeInterval) -> Snapshot? {
        let dir = directory(for: noteID, in: root)
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        if let latest = list(for: noteID, in: root).first,
           Date().timeIntervalSince(latest.date) < minInterval {
            return nil
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss-SSS"
        let name = formatter.string(from: Date()) + ".txt"
        let url = dir.appendingPathComponent(name)
        guard let data = text.data(using: .utf8) else { return nil }
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            return nil
        }
        return Snapshot(id: url, url: url, date: Date(), byteCount: data.count)
    }

    public static func text(of snapshot: Snapshot) -> String {
        (try? String(contentsOf: snapshot.url, encoding: .utf8)) ?? ""
    }

    public static func delete(_ snapshot: Snapshot) {
        try? FileManager.default.removeItem(at: snapshot.url)
    }
}
