import Foundation

/// Turns a Markdown note into prose that sounds right when spoken.
///
/// The synthesizer reads punctuation aloud, so raw Markdown comes out as
/// "hash Weekly plan, asterisk asterisk Markdown asterisk asterisk". This
/// removes the syntax and keeps the words.
///
/// Rules:
/// - Heading markers are dropped; the heading text is kept.
/// - Emphasis markers (`**`, `*`, `_`, `~~`) are dropped; the words stay.
/// - Inline code keeps its text but loses the backticks. Fenced code blocks
///   are skipped entirely: reading code out loud is noise, not meaning.
/// - List markers are dropped; the item text stays.
/// - Blockquote markers are dropped; the quote text stays.
/// - Links become their title; a bare URL is dropped.
/// - Images become their alt text.
/// - Horizontal rules are dropped.
/// - Inline code and code spans do not get emphasis markers removed, because
///   the markers are part of the code.
public enum MarkdownSpeech {
    /// The spoken form of `markdown`, with the syntax removed.
    ///
    /// - Parameter markdown: the note source.
    /// - Returns: prose ready for the synthesizer. Empty when the note holds
    ///   no speakable text.
    public static func prose(from markdown: String) -> String {
        var blocks: [String] = []
        var paragraph: [String] = []
        var index = 0
        let lines = markdown.components(separatedBy: "\n")

        func flushParagraph() {
            let joined = paragraph.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            paragraph.removeAll()
            guard !joined.isEmpty else { return }
            let spoken = inline(joined)
            if !spoken.isEmpty { blocks.append(spoken) }
        }

        while index < lines.count {
            let raw = lines[index]
            let trimmed = raw.trimmingCharacters(in: .whitespaces)

            // Fenced code block: skip it and its contents.
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                let fence = String(trimmed.prefix(while: { $0 == "`" || $0 == "~" }))
                flushParagraph()
                index += 1
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    if candidate.hasPrefix(fence) { index += 1; break }
                    index += 1
                }
                continue
            }

            // Blank line ends the paragraph.
            if trimmed.isEmpty {
                flushParagraph()
                index += 1
                continue
            }

            // Table: read rows as short phrases, not pipe syntax.
            if let parsed = MarkdownTable.table(in: lines, startingAt: index) {
                flushParagraph()
                for row in 0..<parsed.table.rowCount {
                    let cells = (0..<parsed.table.columnCount)
                        .map { inline(parsed.table.cell(row: row, column: $0)) }
                        .filter { !$0.isEmpty }
                    if !cells.isEmpty {
                        blocks.append(cells.joined(separator: ", "))
                    }
                }
                index += parsed.lineCount
                continue
            }

            // Horizontal rule: nothing to say.
            if isHorizontalRule(trimmed) {
                flushParagraph()
                index += 1
                continue
            }

            // Heading: keep the words, drop the hashes.
            if trimmed.hasPrefix("#") {
                flushParagraph()
                let hashes = trimmed.prefix(while: { $0 == "#" }).count
                let text = String(trimmed.dropFirst(hashes)).trimmingCharacters(in: .whitespaces)
                let spoken = inline(text)
                if !spoken.isEmpty { blocks.append(spoken) }
                index += 1
                continue
            }

            // Blockquote: keep the words, drop the markers.
            if trimmed.hasPrefix(">") {
                flushParagraph()
                var quoteLines: [String] = []
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    guard candidate.hasPrefix(">") else { break }
                    quoteLines.append(String(candidate.dropFirst()).trimmingCharacters(in: .whitespaces))
                    index += 1
                }
                let spoken = inline(quoteLines.joined(separator: " "))
                if !spoken.isEmpty { blocks.append(spoken) }
                continue
            }

            // List item: keep the words, drop the marker.
            if let item = listItem(in: trimmed) {
                flushParagraph()
                let spoken = inline(item.text)
                if !spoken.isEmpty { blocks.append(spoken) }
                index += 1
                continue
            }

            paragraph.append(trimmed)
            index += 1
        }

        flushParagraph()
        return blocks.joined(separator: "\n\n")
    }
    /// The spoken form of the rendered preview.
    ///
    /// The preview already dropped Markdown syntax, so this only replaces the
    /// fenced blocks the preview drew as panels, removes picture placeholders
    /// and attachment characters, and gives each block a natural pause.
    public static func prose(fromRendered text: String, skipping ranges: [NSRange]) -> String {
        let masked = NSMutableString(string: text)
        for range in ranges.sorted(by: { $0.location > $1.location }) {
            guard NSMaxRange(range) <= masked.length else { continue }
            masked.replaceCharacters(in: range, with: "\n\n")
        }

        var blocks: [String] = []
        for line in (masked as String).components(separatedBy: "\n") {
            let clean = line
                .replacingOccurrences(of: "\u{FFFC}", with: " ")
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            guard !clean.isEmpty, !isRenderedPlaceholder(clean) else { continue }
            blocks.append(clean)
        }
        return blocks.joined(separator: "\n\n")
    }

    private static let renderedPlaceholders = [
        "Remote image:",
        "Image not found:",
        "Image can't be opened:"
    ]

    private static func isRenderedPlaceholder(_ line: String) -> Bool {
        renderedPlaceholders.contains { line.hasPrefix($0) }
    }

    /// The spoken form of one line of Markdown, without its block markers.
    public static func inline(_ text: String) -> String {
        var result = ""
        var index = text.startIndex
        var inCode = false

        while index < text.endIndex {
            let character = text[index]

            // Inline code: keep the text, drop the backticks, and leave the
            // contents alone.
            if character == "`" {
                inCode.toggle()
                index = text.index(after: index)
                continue
            }

            if !inCode {
                // Images: the alt text is what matters.
                if character == "!" , text[index...].hasPrefix("![") {
                    if let closing = text[index...].firstIndex(of: "]") {
                        let alt = String(text[text.index(index, offsetBy: 2)..<closing])
                        result += alt
                        // Skip past the closing bracket and the URL part.
                        if let paren = text[closing...].firstIndex(of: ")") {
                            index = text.index(after: paren)
                        } else {
                            index = text.index(after: closing)
                        }
                        continue
                    }
                }

                // Links: read the title, not the URL.
                if character == "[" {
                    if let closing = text[index...].firstIndex(of: "]") {
                        let title = String(text[text.index(after: index)..<closing])
                        var after = closing
                        var url = ""
                        if after < text.endIndex {
                            let next = text.index(after: after)
                            if next < text.endIndex, text[next] == "(" {
                                if let paren = text[next...].firstIndex(of: ")") {
                                    url = String(text[text.index(after: next)..<paren])
                                    after = paren
                                }
                            }
                        }
                        result += title.isEmpty ? url : title
                        index = text.index(after: after)
                        continue
                    }
                }

                // Highlight markers are dropped; single equals signs stay.
                if character == "=", text[index...].hasPrefix("==") {
                    index = text.index(index, offsetBy: 2)
                    continue
                }

                // Emphasis markers: drop them, keep the words.
                if character == "*" || character == "_" || character == "~" {
                    var run = 0
                    var cursor = index
                    while cursor < text.endIndex, text[cursor] == character {
                        run += 1
                        cursor = text.index(after: cursor)
                    }
                    index = cursor
                    continue
                }
            }

            result.append(character)
            index = text.index(after: index)
        }

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isHorizontalRule(_ line: String) -> Bool {
        let stripped = line.replacingOccurrences(of: " ", with: "")
        guard stripped.count >= 3 else { return false }
        let first = stripped.first
        guard first == "-" || first == "*" || first == "_" else { return false }
        return stripped.allSatisfy { $0 == first }
    }

    private struct ListItem {
        let text: String
    }

    private static func listItem(in line: String) -> ListItem? {
        // Unordered: -, *, +
        for marker in ["- ", "* ", "+ "] where line.hasPrefix(marker) {
            return ListItem(text: String(line.dropFirst(marker.count)))
        }
        // Ordered: 1. 2) 10.
        let digits = line.prefix(while: { $0.isNumber })
        if !digits.isEmpty {
            let afterDigits = line.index(line.startIndex, offsetBy: digits.count)
            if afterDigits < line.endIndex {
                let next = line[afterDigits]
                if next == "." || next == ")" {
                    let afterMarker = line.index(after: afterDigits)
                    if afterMarker < line.endIndex, line[afterMarker] == " " {
                        return ListItem(text: String(line.dropFirst(line.distance(from: line.startIndex, to: afterMarker))))
                    }
                }
            }
        }
        return nil
    }
}
