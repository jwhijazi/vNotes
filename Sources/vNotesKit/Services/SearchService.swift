import Foundation

/// A note that can be searched.
public struct SearchableNote {
    public let id: UUID
    public let title: String
    public let fileURL: URL?
    public let content: String

    public init(id: UUID = UUID(), title: String, fileURL: URL? = nil, content: String) {
        self.id = id
        self.title = title
        self.fileURL = fileURL
        self.content = content
    }
}

/// One hit inside a note.
public struct SearchResult: Identifiable, Hashable {
    public let id: UUID
    public let noteID: UUID
    public let title: String
    public let fileURL: URL?
    public let snippet: String
    public let lineNumber: Int
    public let matchRangeInLine: Range<String.Index>

    public init(id: UUID = UUID(), noteID: UUID, title: String, fileURL: URL?, snippet: String, lineNumber: Int, matchRangeInLine: Range<String.Index>) {
        self.id = id
        self.noteID = noteID
        self.title = title
        self.fileURL = fileURL
        self.snippet = snippet
        self.lineNumber = lineNumber
        self.matchRangeInLine = matchRangeInLine
    }
}

public enum SearchService {
    /// Plain, case-insensitive full-text search across the given notes.
    public static func search(query: String, in notes: [SearchableNote]) -> [SearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var results: [SearchResult] = []
        for note in notes {
            let lines = note.content.components(separatedBy: "\n")
            for (index, line) in lines.enumerated() {
                let lowerLine = line.lowercased()
                let lowerQuery = trimmed.lowercased()
                var searchStart = lowerLine.startIndex
                while let found = lowerLine.range(of: lowerQuery, range: searchStart..<lowerLine.endIndex) {
                    let snippet = makeSnippet(line: line, match: found)
                    let relative = line.distance(from: line.startIndex, to: found.lowerBound)..<line.distance(from: line.startIndex, to: found.upperBound)
                    results.append(SearchResult(noteID: note.id, title: note.title, fileURL: note.fileURL,
                                                snippet: snippet, lineNumber: index + 1,
                                                matchRangeInLine: line.index(line.startIndex, offsetBy: relative.lowerBound)..<line.index(line.startIndex, offsetBy: relative.upperBound)))
                    searchStart = found.upperBound
                    if results.count > 500 { return results }
                }
            }
        }
        return results
    }

    /// Builds a short context window around the match.
    static func makeSnippet(line: String, match: Range<String.Index>) -> String {
        let limit = 60
        let start = line.index(match.lowerBound, offsetBy: -limit, limitedBy: line.startIndex) ?? line.startIndex
        let end = line.index(match.upperBound, offsetBy: limit, limitedBy: line.endIndex) ?? line.endIndex
        var snippet = String(line[start..<end]).trimmingCharacters(in: .whitespaces)
        if start > line.startIndex { snippet = "…" + snippet }
        if end < line.endIndex { snippet += "…" }
        return snippet
    }
}
