import Foundation

enum AssistantContextKind: String, Sendable {
    case selection
    case wholeNote

    var label: String {
        switch self {
        case .selection: return "Selection"
        case .wholeNote: return "Whole note"
        }
    }
}

/// What the Assistant will send with a question. A selection wins when it is
/// present; otherwise the whole note is used. Very long text is shortened
/// before it goes to the provider, and the chip says so.
struct AssistantContext: Equatable, Sendable {
    let kind: AssistantContextKind
    let text: String
    let wordCount: Int
    let isTruncated: Bool
    let limitWords: Int

    var chip: String {
        if isTruncated {
            return "\(kind.label) · shortened to \(limitWords.formatted()) words"
        }
        return "\(kind.label) · \(wordCount.formatted()) words"
    }

    static func make(selection: String?,
                     note: String,
                     limitWords: Int = 6_000) -> AssistantContext {
        let cleanSelection = selection?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let source = cleanSelection.isEmpty ? note : cleanSelection
        let kind: AssistantContextKind = cleanSelection.isEmpty ? .wholeNote : .selection
        let words = wordCount(in: source)

        guard words > limitWords else {
            return AssistantContext(kind: kind,
                                    text: source,
                                    wordCount: words,
                                    isTruncated: false,
                                    limitWords: limitWords)
        }

        let shortened = shorten(source, to: limitWords)
        return AssistantContext(kind: kind,
                                text: shortened,
                                wordCount: words,
                                isTruncated: true,
                                limitWords: limitWords)
    }

    /// Keeps whole lines where possible so Markdown structure survives. A
    /// single very long line is cut at a word boundary.
    private static func shorten(_ text: String, to limit: Int) -> String {
        var kept: [String] = []
        var count = 0

        for line in text.components(separatedBy: "\n") {
            let lineWords = wordCount(in: line)
            if count + lineWords <= limit {
                kept.append(line)
                count += lineWords
                continue
            }

            let remaining = limit - count
            if remaining > 0 {
                let pieces = line.split(whereSeparator: { $0.isWhitespace })
                kept.append(pieces.prefix(remaining).joined(separator: " "))
            }
            break
        }

        return kept.joined(separator: "\n")
    }

    private static func wordCount(in text: String) -> Int {
        text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).count
    }
}
