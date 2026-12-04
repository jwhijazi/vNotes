import Foundation

/// A Markdown table with a header row, body rows, and per-column alignment.
///
/// The note stays plain text. This type parses a table at the caret so the
/// editor can open it in the table sheet and serialize it back afterwards.
public struct MarkdownTable: Equatable {
    public enum Alignment: String, CaseIterable, Identifiable {
        case none
        case left
        case center
        case right

        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .none: return "Default"
            case .left: return "Left"
            case .center: return "Center"
            case .right: return "Right"
            }
        }
    }

    public struct Located {
        public let table: MarkdownTable
        public let range: NSRange

        public init(table: MarkdownTable, range: NSRange) {
            self.table = table
            self.range = range
        }
    }

    public var headers: [String]
    public var rows: [[String]]
    public var alignments: [Alignment]

    public init(headers: [String],
                rows: [[String]] = [],
                alignments: [Alignment] = []) {
        self.headers = headers.isEmpty ? ["Column 1"] : headers
        self.rows = rows
        self.alignments = alignments
        normalize()
    }

    /// The table inserted by a first-time **Insert Table…** command.
    public static var new: MarkdownTable {
        MarkdownTable(headers: ["Column 1", "Column 2", "Column 3"],
                      rows: [["", "", ""], ["", "", ""]])
    }

    public var columnCount: Int { headers.count }
    public var rowCount: Int { rows.count + 1 }

    // MARK: - Cells

    public func cell(row: Int, column: Int) -> String {
        guard row >= 0, row < rowCount, column >= 0, column < columnCount else {
            return ""
        }
        return row == 0 ? headers[column] : rows[row - 1][column]
    }

    public mutating func setCell(_ value: String, row: Int, column: Int) {
        guard row >= 0, row < rowCount, column >= 0, column < columnCount else {
            return
        }
        if row == 0 {
            headers[column] = value
        } else {
            rows[row - 1][column] = value
        }
    }

    public mutating func setAlignment(_ alignment: Alignment, column: Int) {
        guard column >= 0, column < columnCount else { return }
        alignments[column] = alignment
    }

    // MARK: - Rows

    /// Inserts an empty body row before a display row. Display row 0 is the
    /// header; inserting before it does nothing.
    public mutating func insertRow(before displayRow: Int) {
        guard displayRow > 0 else { return }
        let index = min(max(displayRow - 1, 0), rows.count)
        rows.insert(Array(repeating: "", count: columnCount), at: index)
    }

    /// Inserts an empty body row after a display row. Inserting after the
    /// header adds the first body row.
    public mutating func insertRow(after displayRow: Int) {
        guard displayRow >= 0 else { return }
        let index = min(max(displayRow, 0), rows.count)
        rows.insert(Array(repeating: "", count: columnCount), at: index)
    }

    public mutating func deleteRow(at displayRow: Int) {
        guard displayRow > 0, displayRow <= rows.count else { return }
        rows.remove(at: displayRow - 1)
    }

    // MARK: - Columns

    public mutating func insertColumn(before index: Int) {
        let column = min(max(index, 0), columnCount)
        headers.insert("", at: column)
        alignments.insert(.none, at: column)
        for row in rows.indices {
            rows[row].insert("", at: column)
        }
    }

    public mutating func insertColumn(after index: Int) {
        insertColumn(before: index + 1)
    }

    public mutating func deleteColumn(at index: Int) {
        guard columnCount > 1, index >= 0, index < columnCount else { return }
        headers.remove(at: index)
        alignments.remove(at: index)
        for row in rows.indices {
            rows[row].remove(at: index)
        }
    }

    // MARK: - Markdown

    /// The table as readable Markdown, padded so the raw source stays aligned.
    public var markdown: String {
        let widths = (0..<columnCount).map { column in
            let cells = [headers[column]] + rows.map { $0[column] }
            let contentWidth = cells.map { sanitized($0).count }.max() ?? 0
            return max(minimumWidth(for: alignments[column]), contentWidth)
        }

        let headerLine = line(headers, widths: widths)
        let separatorCells = (0..<columnCount).map {
            separator(for: alignments[$0], width: widths[$0])
        }
        var lines = [headerLine, line(separatorCells, widths: widths)]
        lines.append(contentsOf: rows.map { line($0, widths: widths) })
        return lines.joined(separator: "\n")
    }

    // MARK: - Finding a table

    /// The table block around `index`, or nil when the caret is outside one.
    public static func table(in source: String, containing index: Int) -> Located? {
        let lines = linesWithRanges(in: source)
        guard !lines.isEmpty else { return nil }
        let texts = lines.map(\.text)
        let ns = source as NSString
        let clamped = max(0, min(index, ns.length))

        var cursor = 0
        while cursor < texts.count {
            guard let parsed = table(in: texts, startingAt: cursor) else {
                cursor += 1
                continue
            }
            let lastLine = cursor + parsed.lineCount - 1
            let range = NSRange(location: lines[cursor].range.location,
                                length: NSMaxRange(lines[lastLine].range)
                                    - lines[cursor].range.location)
            if clamped >= range.location && clamped <= NSMaxRange(range) {
                return Located(table: parsed.table, range: range)
            }
            cursor += parsed.lineCount
        }
        return nil
    }

    /// Parses one table starting at `index` in an array of lines.
    static func table(in lines: [String],
                      startingAt index: Int) -> (table: MarkdownTable, lineCount: Int)? {
        guard index >= 0, index + 1 < lines.count else { return nil }
        let headerLine = lines[index]
        guard headerLine.contains("|") else { return nil }

        let headers = splitCells(headerLine)
        let delimiter = splitCells(lines[index + 1])
        guard !headers.isEmpty,
              headers.count == delimiter.count,
              delimiter.allSatisfy(isDelimiterCell) else { return nil }

        var rows: [[String]] = []
        var lastLine = index + 1
        var cursor = index + 2
        while cursor < lines.count {
            let line = lines[cursor]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty,
                  line.contains("|"),
                  !trimmed.hasPrefix("```"),
                  !trimmed.hasPrefix("~~~") else { break }
            rows.append(splitCells(line))
            lastLine = cursor
            cursor += 1
        }

        let table = MarkdownTable(headers: headers,
                                  rows: rows,
                                  alignments: delimiter.map(alignment(for:)))
        return (table, lastLine - index + 1)
    }

    // MARK: - Private

    private mutating func normalize() {
        if headers.isEmpty { headers = ["Column 1"] }

        if alignments.count < headers.count {
            alignments.append(contentsOf: Array(repeating: .none,
                                               count: headers.count - alignments.count))
        } else if alignments.count > headers.count {
            alignments = Array(alignments.prefix(headers.count))
        }

        for index in rows.indices {
            if rows[index].count < headers.count {
                rows[index].append(contentsOf: Array(repeating: "",
                                                     count: headers.count - rows[index].count))
            } else if rows[index].count > headers.count {
                rows[index] = Array(rows[index].prefix(headers.count))
            }
        }
    }

    private func line(_ cells: [String], widths: [Int]) -> String {
        let padded = zip(cells, widths).map { pad(sanitized($0), to: $1) }
        return "| " + padded.joined(separator: " | ") + " |"
    }

    private func pad(_ text: String, to width: Int) -> String {
        text + String(repeating: " ", count: max(0, width - text.count))
    }

    private func sanitized(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "|", with: "\\|")
            .trimmingCharacters(in: .whitespaces)
    }

    private func minimumWidth(for alignment: Alignment) -> Int {
        switch alignment {
        case .none: return 3
        case .left, .right: return 4
        case .center: return 5
        }
    }

    private func separator(for alignment: Alignment, width: Int) -> String {
        switch alignment {
        case .none:
            return String(repeating: "-", count: max(3, width))
        case .left:
            return ":" + String(repeating: "-", count: max(3, width - 1))
        case .right:
            return String(repeating: "-", count: max(3, width - 1)) + ":"
        case .center:
            return ":" + String(repeating: "-", count: max(3, width - 2)) + ":"
        }
    }

    private static func splitCells(_ line: String) -> [String] {
        var body = line.trimmingCharacters(in: .whitespaces)
        if body.hasPrefix("|") { body.removeFirst() }
        if body.hasSuffix("|") { body.removeLast() }

        let characters = Array(body)
        var cells: [String] = []
        var current = ""
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character == "\\",
               index + 1 < characters.count,
               characters[index + 1] == "|" {
                current.append("|")
                index += 2
                continue
            }
            if character == "|" {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(character)
            }
            index += 1
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    private static func isDelimiterCell(_ cell: String) -> Bool {
        let trimmed = cell.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }

        let hasLeadingColon = trimmed.hasPrefix(":")
        let hasTrailingColon = trimmed.hasSuffix(":")
        let start = hasLeadingColon ? trimmed.index(after: trimmed.startIndex) : trimmed.startIndex
        let end = hasTrailingColon ? trimmed.index(before: trimmed.endIndex) : trimmed.endIndex
        guard start <= end else { return false }

        let core = trimmed[start..<end]
        return core.count >= 3 && core.allSatisfy { $0 == "-" }
    }

    private static func alignment(for cell: String) -> Alignment {
        let trimmed = cell.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix(":") && trimmed.hasSuffix(":") { return .center }
        if trimmed.hasPrefix(":") { return .left }
        if trimmed.hasSuffix(":") { return .right }
        return .none
    }

    private static func linesWithRanges(in source: String)
        -> [(range: NSRange, text: String)] {
        let ns = source as NSString
        var lines: [(range: NSRange, text: String)] = []
        var location = 0
        while location < ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: location, length: 0))
            var contentLength = lineRange.length
            while contentLength > 0 {
                let character = ns.character(at: lineRange.location + contentLength - 1)
                if character == 10 || character == 13 {
                    contentLength -= 1
                } else {
                    break
                }
            }
            let contentRange = NSRange(location: lineRange.location,
                                       length: contentLength)
            lines.append((contentRange, ns.substring(with: contentRange)))
            location = NSMaxRange(lineRange)
        }
        return lines
    }
}

extension NSAttributedString.Key {
    /// Marks a table cell so the preview does not replace its table paragraph
    /// style with the body paragraph style.
    static let vNotesTableBlock = NSAttributedString.Key("vNotesTableBlock")
}
