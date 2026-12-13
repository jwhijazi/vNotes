import AppKit

/// Applies visual Markdown styling to the source editor.
///
/// This changes text attributes only, never the string. Undo, find, copy, and
/// the note file stay plain text. Colors are dynamic, so light, dark, and
/// Increase Contrast follow the window.
@MainActor
final class MarkdownStyler {
    private struct StyleKey: Equatable {
        let text: String
        let fontName: String
        let fontSize: CGFloat
        let enabled: Bool
        let accent: String
    }

    /// The text that was styled last, so a restyle can start from where the
    /// previous one finished instead of redoing the whole note.
    private var styledText: String = ""
    /// Blocks that were styled as fenced code, kept so they can be put back
    /// when a restyle has to undo them.
    private var styledCodeBlocks: [NSRange] = []

    private struct InlineHit {
        enum Kind { case code, bold, italic, strike, highlight, link, image }
        let kind: Kind
        let fullRange: NSRange
        let innerRange: NSRange
    }

    private var lastKey: StyleKey?

    func style(_ textView: NSTextView, baseFont: NSFont, enabled: Bool, force: Bool = false) {
        guard !textView.hasMarkedText(), let storage = textView.textStorage else { return }

        let key = StyleKey(text: textView.string,
                           fontName: baseFont.fontName,
                           fontSize: baseFont.pointSize,
                           enabled: enabled,
                           accent: ThemeStore.shared.accent.rawValue)
        guard force || key != lastKey else { return }
        lastKey = key

        let paragraphStyle = textView.defaultParagraphStyle ?? NSMutableParagraphStyle()
        let fullRange = NSRange(location: 0, length: storage.length)
        let baseAttributes: [NSAttributedString.Key: Any] = [
            .font: baseFont,
            .foregroundColor: NSColor.labelColor
        ]

        // Restyling the whole note on every keystroke is what makes AppKit
        // re-lay out the document view, and that re-layout is what jumps the
        // scroll position. When only a few characters changed, restyle the
        // lines around the edit and leave the rest of the note alone.
        let editRange = changedRange(from: styledText, to: textView.string)
        let incremental = !force
            && editRange != nil
            && !overlapsCodeBlock(editRange ?? NSRange(location: 0, length: 0))

        storage.beginEditing()
        if let editRange, incremental {
            let lineRange = lineRange(around: editRange, in: storage)
            storage.setAttributes(baseAttributes, range: lineRange)
            storage.addAttribute(.paragraphStyle, value: paragraphStyle, range: lineRange)
            var codeBlocks = styledCodeBlocks
            if enabled, lineRange.length > 0 {
                let blocks = applyMarkdown(to: storage,
                                           baseFont: baseFont,
                                           baseParagraphStyle: paragraphStyle,
                                           range: lineRange)
                codeBlocks = mergedCodeBlocks(styledCodeBlocks, blocks, lineRange)
            }
            storage.endEditing()
            if let noteTextView = textView as? NoteTextView {
                noteTextView.codeBlockRanges = codeBlocks
            }
            styledText = textView.string
            styledCodeBlocks = codeBlocks
            return
        }

        storage.setAttributes(baseAttributes, range: fullRange)
        storage.addAttribute(.paragraphStyle, value: paragraphStyle, range: fullRange)
        var codeBlocks: [NSRange] = []
        if enabled, fullRange.length > 0 {
            codeBlocks = applyMarkdown(to: storage,
                                       baseFont: baseFont,
                                       baseParagraphStyle: paragraphStyle)
        }
        storage.endEditing()

        styledText = textView.string
        styledCodeBlocks = codeBlocks
        if let noteTextView = textView as? NoteTextView {
            noteTextView.codeBlockRanges = codeBlocks
        }
    }

    /// The range of characters that changed between two versions of the note.
    private func changedRange(from old: String, to new: String) -> NSRange? {
        guard old != new else { return nil }
        let oldNS = old as NSString
        let newNS = new as NSString
        var prefix = 0
        let shortest = min(oldNS.length, newNS.length)
        while prefix < shortest,
              oldNS.character(at: prefix) == newNS.character(at: prefix) {
            prefix += 1
        }
        var suffix = 0
        while suffix < shortest - prefix,
              oldNS.character(at: oldNS.length - 1 - suffix)
                == newNS.character(at: newNS.length - 1 - suffix) {
            suffix += 1
        }
        let oldChanged = NSRange(location: prefix,
                                 length: oldNS.length - suffix - prefix)
        let newChanged = NSRange(location: prefix,
                                 length: newNS.length - suffix - prefix)
        return NSIntersectionRange(oldChanged, newChanged).length > 0
            ? newChanged
            : NSRange(location: prefix, length: 0)
    }

    /// The whole lines that contain the changed range.
    private func lineRange(around range: NSRange, in storage: NSTextStorage) -> NSRange {
        let ns = storage.string as NSString
        let location = min(range.location, max(0, ns.length - 1))
        let start = ns.lineRange(for: NSRange(location: location, length: 0)).location
        let endLocation = min(NSMaxRange(range), ns.length)
        var end = ns.length
        if endLocation < ns.length {
            end = ns.lineRange(for: NSRange(location: endLocation, length: 0)).location
        }
        return NSRange(location: start, length: max(0, end - start))
    }

    private func overlapsCodeBlock(_ range: NSRange) -> Bool {
        styledCodeBlocks.contains { NSIntersectionRange($0, range).length > 0 }
    }

    private func mergedCodeBlocks(_ existing: [NSRange],
                                  _ added: [NSRange],
                                  _ lineRange: NSRange) -> [NSRange] {
        var result = existing.filter { NSIntersectionRange($0, lineRange).length == 0 }
        result.append(contentsOf: added)
        return result.sorted { $0.location < $1.location }
    }

    // MARK: - Blocks

    private func applyMarkdown(to storage: NSTextStorage,
                               baseFont: NSFont,
                               baseParagraphStyle: NSParagraphStyle,
                               range: NSRange? = nil) -> [NSRange] {
        let ns = storage.string as NSString
        let region = range ?? NSRange(location: 0, length: ns.length)
        var cursor = region.location
        var inFence = false
        var fenceStart: NSRange?
        var codeBlocks: [NSRange] = []

        while cursor < NSMaxRange(region) {
            let lineRange = ns.lineRange(for: NSRange(location: cursor, length: 0))
            cursor = NSMaxRange(lineRange)

            let contentRange = self.contentRange(of: lineRange, in: ns)
            guard contentRange.length > 0 else { continue }
            let trimmedRange = self.trimmedRange(of: contentRange, in: ns)
            guard trimmedRange.length > 0 else { continue }
            let trimmed = ns.substring(with: trimmedRange)

            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                setColor(.tertiaryLabelColor, range: trimmedRange, in: storage)
                if inFence {
                    inFence = false
                    if let start = fenceStart {
                        codeBlocks.append(NSRange(location: start.location,
                                                  length: NSMaxRange(lineRange) - start.location))
                        fenceStart = nil
                    }
                } else {
                    inFence = true
                    fenceStart = lineRange
                }
                continue
            }

            if inFence {
                addFont(monospaced(baseFont), range: contentRange, in: storage)
                continue
            }

            if isHorizontalRule(trimmed) {
                setColor(.tertiaryLabelColor, range: trimmedRange, in: storage)
                continue
            }

            if let markerLength = headingMarkerLength(in: trimmed) {
                let markerRange = NSRange(location: trimmedRange.location, length: markerLength)
                setColor(.tertiaryLabelColor, range: markerRange, in: storage)

                let textRange = NSRange(location: NSMaxRange(markerRange),
                                        length: trimmedRange.length - markerLength)
                guard textRange.length > 0 else { continue }
                let headingFont = bold(baseFont)
                addFont(headingFont, range: textRange, in: storage)
                applyInline(to: storage, in: textRange, fallback: headingFont)
                continue
            }

            if trimmed.hasPrefix(">") {
                let markerLength = quoteMarkerLength(in: trimmed)
                let markerRange = NSRange(location: trimmedRange.location, length: markerLength)
                setColor(.tertiaryLabelColor, range: markerRange, in: storage)

                let textRange = NSRange(location: NSMaxRange(markerRange),
                                        length: trimmedRange.length - markerLength)
                if textRange.length > 0 {
                    setColor(.secondaryLabelColor, range: textRange, in: storage)
                    applyInline(to: storage, in: textRange, fallback: baseFont)
                }
                continue
            }

            if let markerLength = listMarkerLength(in: trimmed) {
                let markerRange = NSRange(location: trimmedRange.location, length: markerLength)
                setColor(.tertiaryLabelColor, range: markerRange, in: storage)

                let textRange = NSRange(location: NSMaxRange(markerRange),
                                        length: trimmedRange.length - markerLength)
                if textRange.length > 0 {
                    applyInline(to: storage, in: textRange, fallback: baseFont)
                }
                continue
            }

            applyInline(to: storage, in: trimmedRange, fallback: baseFont)
        }

        if let start = fenceStart, ns.length > start.location {
            codeBlocks.append(NSRange(location: start.location, length: ns.length - start.location))
        }
        applyCodeBlockParagraphs(codeBlocks, to: storage, base: baseParagraphStyle)
        return codeBlocks
    }

    /// Insets the text of a fenced block so the panel has padding, and adds the
    /// space above and below the panel. Only the first and last line carry the
    /// vertical spacing, so the code lines stay tight.
    private func applyCodeBlockParagraphs(_ blocks: [NSRange],
                                          to storage: NSTextStorage,
                                          base: NSParagraphStyle) {
        guard !blocks.isEmpty else { return }
        let ns = storage.string as NSString

        for block in blocks {
            var lines: [NSRange] = []
            var cursor = block.location
            let end = NSMaxRange(block)
            while cursor < end {
                let lineRange = ns.lineRange(for: NSRange(location: cursor, length: 0))
                let lineEnd = min(NSMaxRange(lineRange), end)
                lines.append(NSRange(location: cursor, length: lineEnd - cursor))
                cursor = NSMaxRange(lineRange)
            }

            for (index, lineRange) in lines.enumerated() {
                let style = (base.mutableCopy() as? NSMutableParagraphStyle)
                    ?? NSMutableParagraphStyle()
                style.headIndent = CodeBlockStyle.horizontalInset
                style.firstLineHeadIndent = CodeBlockStyle.horizontalInset
                style.tailIndent = -CodeBlockStyle.horizontalInset
                style.paragraphSpacingBefore = index == 0 ? CodeBlockStyle.blockSpacing : 0
                style.paragraphSpacing = index == lines.count - 1 ? CodeBlockStyle.blockSpacing : 0
                storage.addAttribute(.paragraphStyle, value: style, range: lineRange)
            }
        }
    }

    // MARK: - Inline

    private func applyInline(to storage: NSTextStorage,
                             in range: NSRange,
                             fallback: NSFont) {
        let ns = storage.string as NSString
        var cursor = range.location
        let limit = NSMaxRange(range)

        while cursor < limit {
            guard let hit = nextInlineHit(in: ns, from: cursor, limit: limit) else { break }

            switch hit.kind {
            case .code:
                setColor(.tertiaryLabelColor,
                         range: NSRange(location: hit.fullRange.location, length: 1),
                         in: storage)
                setColor(.tertiaryLabelColor,
                         range: NSRange(location: NSMaxRange(hit.fullRange) - 1, length: 1),
                         in: storage)
                let font = font(at: hit.innerRange.location, in: storage, fallback: fallback)
                let weight: NSFont.Weight = font.fontDescriptor.symbolicTraits.contains(.bold) ? .bold : .regular
                storage.addAttributes([
                    .font: NSFont.monospacedSystemFont(ofSize: font.pointSize, weight: weight),
                    .backgroundColor: inlineCodeBackground()
                ], range: hit.innerRange)

            case .bold:
                setColor(.tertiaryLabelColor,
                         range: NSRange(location: hit.fullRange.location, length: 2),
                         in: storage)
                setColor(.tertiaryLabelColor,
                         range: NSRange(location: NSMaxRange(hit.fullRange) - 2, length: 2),
                         in: storage)
                let font = font(at: hit.innerRange.location, in: storage, fallback: fallback)
                addFont(bold(font), range: hit.innerRange, in: storage)

            case .italic:
                setColor(.tertiaryLabelColor,
                         range: NSRange(location: hit.fullRange.location, length: 1),
                         in: storage)
                setColor(.tertiaryLabelColor,
                         range: NSRange(location: NSMaxRange(hit.fullRange) - 1, length: 1),
                         in: storage)
                let font = font(at: hit.innerRange.location, in: storage, fallback: fallback)
                addFont(italic(font), range: hit.innerRange, in: storage)

            case .strike:
                setColor(.tertiaryLabelColor,
                         range: NSRange(location: hit.fullRange.location, length: 2),
                         in: storage)
                setColor(.tertiaryLabelColor,
                         range: NSRange(location: NSMaxRange(hit.fullRange) - 2, length: 2),
                         in: storage)
                storage.addAttribute(.strikethroughStyle,
                                     value: NSUnderlineStyle.single.rawValue,
                                     range: hit.innerRange)

            case .highlight:
                setColor(.tertiaryLabelColor,
                         range: NSRange(location: hit.fullRange.location, length: 2),
                         in: storage)
                setColor(.tertiaryLabelColor,
                         range: NSRange(location: NSMaxRange(hit.fullRange) - 2, length: 2),
                         in: storage)
                storage.addAttribute(.backgroundColor,
                                     value: MarkdownHighlightStyle.fill,
                                     range: hit.innerRange)
                // Nested emphasis inside a highlight keeps its own styling.
                applyInline(to: storage, in: hit.innerRange, fallback: fallback)

            case .link:
                setColor(.tertiaryLabelColor,
                         range: NSRange(location: hit.fullRange.location, length: 1),
                         in: storage)
                setColor(.tertiaryLabelColor,
                         range: NSRange(location: NSMaxRange(hit.innerRange),
                                        length: NSMaxRange(hit.fullRange) - NSMaxRange(hit.innerRange)),
                         in: storage)
                storage.addAttributes([
                    .foregroundColor: linkColor(),
                    .underlineStyle: NSUnderlineStyle.single.rawValue
                ], range: hit.innerRange)

            case .image:
                // One muted unit: the `![`, the alt text, and the `](path)`.
                // It is text in the source editor, not a clickable link.
                setColor(.tertiaryLabelColor,
                         range: NSRange(location: hit.fullRange.location, length: 2),
                         in: storage)
                setColor(.secondaryLabelColor,
                         range: hit.innerRange,
                         in: storage)
                setColor(.tertiaryLabelColor,
                         range: NSRange(location: NSMaxRange(hit.innerRange),
                                        length: NSMaxRange(hit.fullRange) - NSMaxRange(hit.innerRange)),
                         in: storage)
            }

            cursor = NSMaxRange(hit.fullRange)
        }
    }

    private func nextInlineHit(in ns: NSString, from start: Int, limit: Int) -> InlineHit? {
        guard limit > start else { return nil }
        let search = NSRange(location: start, length: limit - start)
        var hits: [InlineHit] = []

        if let open = find("`", in: ns, range: search),
           let close = find("`", in: ns,
                            range: NSRange(location: open + 1, length: limit - open - 1)),
           close > open + 1 {
            let full = NSRange(location: open, length: close - open + 1)
            hits.append(InlineHit(kind: .code,
                                  fullRange: full,
                                  innerRange: NSRange(location: open + 1, length: close - open - 1)))
        }

        if let open = find("**", in: ns, range: search),
           let close = find("**", in: ns,
                            range: NSRange(location: open + 2, length: limit - open - 2)),
           close > open + 2 {
            let full = NSRange(location: open, length: close - open + 2)
            hits.append(InlineHit(kind: .bold,
                                  fullRange: full,
                                  innerRange: NSRange(location: open + 2, length: close - open - 2)))
        }

        if let open = find("~~", in: ns, range: search),
           let close = find("~~", in: ns,
                            range: NSRange(location: open + 2, length: limit - open - 2)),
           close > open + 2 {
            let full = NSRange(location: open, length: close - open + 2)
            hits.append(InlineHit(kind: .strike,
                                  fullRange: full,
                                  innerRange: NSRange(location: open + 2, length: close - open - 2)))
        }

        if let open = find("==", in: ns, range: search),
           let close = find("==", in: ns,
                            range: NSRange(location: open + 2, length: limit - open - 2)),
           close > open + 2 {
            let full = NSRange(location: open, length: close - open + 2)
            hits.append(InlineHit(kind: .highlight,
                                  fullRange: full,
                                  innerRange: NSRange(location: open + 2, length: close - open - 2)))
        }

        if let open = find("*", in: ns, range: search),
           !isDoubleStar(at: open, in: ns, limit: limit),
           let close = findSingleStar(in: ns, after: open + 1, limit: limit),
           close > open + 1 {
            let full = NSRange(location: open, length: close - open + 1)
            hits.append(InlineHit(kind: .italic,
                                  fullRange: full,
                                  innerRange: NSRange(location: open + 1, length: close - open - 1)))
        }

        if let open = find("[", in: ns, range: search),
           let closeBracket = find("]", in: ns,
                                   range: NSRange(location: open + 1, length: limit - open - 1)) {
            let afterBracket = closeBracket + 1
            if afterBracket < limit,
               ns.character(at: afterBracket) == 40,
               let closeParen = find(")", in: ns,
                                     range: NSRange(location: afterBracket + 1,
                                                    length: limit - afterBracket - 1)) {
                let titleRange = NSRange(location: open + 1, length: closeBracket - open - 1)
                // `![alt](path)` is an image. The `!` belongs to the marker,
                // so the whole construct is styled as one unit.
                let isImage = open > start && ns.character(at: open - 1) == 33
                let markerStart = isImage ? open - 1 : open
                if titleRange.length > 0 || isImage {
                    hits.append(InlineHit(kind: isImage ? .image : .link,
                                          fullRange: NSRange(location: markerStart,
                                                             length: closeParen - markerStart + 1),
                                          innerRange: titleRange))
                }
            }
        }

        return hits.min { lhs, rhs in
            if lhs.fullRange.location == rhs.fullRange.location {
                return lhs.fullRange.length > rhs.fullRange.length
            }
            return lhs.fullRange.location < rhs.fullRange.location
        }
    }

    private func find(_ needle: String, in ns: NSString, range: NSRange) -> Int? {
        guard range.length > 0 else { return nil }
        let result = ns.range(of: needle, options: [], range: range)
        return result.location == NSNotFound ? nil : result.location
    }

    private func isDoubleStar(at index: Int, in ns: NSString, limit: Int) -> Bool {
        let before = index > 0 ? ns.character(at: index - 1) : 0
        let after = index + 1 < limit ? ns.character(at: index + 1) : 0
        return before == 42 || after == 42
    }

    private func findSingleStar(in ns: NSString, after start: Int, limit: Int) -> Int? {
        var cursor = start
        while cursor < limit {
            if ns.character(at: cursor) == 42,
               !isDoubleStar(at: cursor, in: ns, limit: limit) {
                return cursor
            }
            cursor += 1
        }
        return nil
    }

    // MARK: - Line shapes

    private func contentRange(of lineRange: NSRange, in ns: NSString) -> NSRange {
        var end = NSMaxRange(lineRange)
        while end > lineRange.location {
            let character = ns.character(at: end - 1)
            if character == 10 || character == 13 {
                end -= 1
            } else {
                break
            }
        }
        return NSRange(location: lineRange.location, length: end - lineRange.location)
    }

    private func trimmedRange(of range: NSRange, in ns: NSString) -> NSRange {
        var start = range.location
        while start < NSMaxRange(range) {
            let character = ns.character(at: start)
            if character == 32 || character == 9 {
                start += 1
            } else {
                break
            }
        }
        return NSRange(location: start, length: NSMaxRange(range) - start)
    }

    private func headingMarkerLength(in text: String) -> Int? {
        let hashes = text.prefix(while: { $0 == "#" }).count
        guard hashes > 0, hashes <= 6 else { return nil }
        guard text.dropFirst(hashes).first == " " else { return nil }
        return hashes + 1
    }

    private func quoteMarkerLength(in text: String) -> Int {
        var length = 0
        for character in text {
            if character == ">" {
                length += 1
            } else if character == " ", length > 0 {
                length += 1
            } else {
                break
            }
        }
        return max(length, 1)
    }

    private func listMarkerLength(in text: String) -> Int? {
        if text.hasPrefix("- ") || text.hasPrefix("* ") || text.hasPrefix("+ ") {
            return 2
        }
        let digits = text.prefix(while: { $0.isNumber })
        guard !digits.isEmpty else { return nil }
        return text.dropFirst(digits.count).hasPrefix(". ") ? digits.count + 2 : nil
    }

    private func isHorizontalRule(_ text: String) -> Bool {
        let stripped = text.replacingOccurrences(of: " ", with: "")
        guard stripped.count >= 3, let first = stripped.first else { return false }
        let markers: [Character] = ["-", "*", "_"]
        guard markers.contains(first) else { return false }
        return stripped.allSatisfy { $0 == first }
    }

    // MARK: - Fonts and colors

    private func font(at location: Int, in storage: NSTextStorage, fallback: NSFont) -> NSFont {
        guard location < storage.length,
              let font = storage.attribute(.font, at: location, effectiveRange: nil) as? NSFont else {
            return fallback
        }
        return font
    }

    private func monospaced(_ font: NSFont) -> NSFont {
        NSFont.monospacedSystemFont(ofSize: font.pointSize, weight: .regular)
    }

    private func bold(_ font: NSFont) -> NSFont {
        adding(.bold, to: font)
    }

    private func italic(_ font: NSFont) -> NSFont {
        adding(.italic, to: font)
    }

    private func adding(_ trait: NSFontDescriptor.SymbolicTraits, to font: NSFont) -> NSFont {
        let traits = font.fontDescriptor.symbolicTraits.union(trait)
        let descriptor = font.fontDescriptor.withSymbolicTraits(traits)
        return NSFont(descriptor: descriptor, size: font.pointSize) ?? font
    }

    private func setColor(_ color: NSColor, range: NSRange, in storage: NSTextStorage) {
        guard range.length > 0 else { return }
        storage.addAttribute(.foregroundColor, value: color, range: range)
    }

    private func addFont(_ font: NSFont, range: NSRange, in storage: NSTextStorage) {
        guard range.length > 0 else { return }
        storage.addAttribute(.font, value: font, range: range)
    }

    private func linkColor() -> NSColor {
        let accent = Palette.accentNSColor
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return AccentColor.text(for: accent, isDark: isDark)
        }
    }

    private func inlineCodeBackground() -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return isDark
                ? NSColor.white.withAlphaComponent(0.08)
                : NSColor.black.withAlphaComponent(0.06)
        }
    }
}
