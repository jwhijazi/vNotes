import AppKit

/// A small, dependency-free Markdown renderer.
///
/// Supports: ATX headings, bold/italic/strikethrough, inline code, fenced code
/// blocks, blockquotes, ordered/unordered lists, horizontal rules, links and
/// paragraphs. Output is an `NSAttributedString` ready for an `NSTextView`.
public enum MarkdownRenderer {
    // MARK: - Public API

    public static func render(_ source: String,
                              baseFont: NSFont,
                              linkColor: NSColor = .linkColor,
                              assetBaseURL: URL? = nil,
                              imageMaxWidth: CGFloat = 640) -> NSAttributedString {
        let output = NSMutableAttributedString()
        let lines = source.components(separatedBy: "\n")
        var index = 0

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                output.append(NSAttributedString(string: "\n"))
                index += 1
                continue
            }

            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                let fence = String(trimmed.prefix(while: { $0 == "`" || $0 == "~" }))
                let language = String(trimmed.dropFirst(fence.count)).trimmingCharacters(in: .whitespaces)
                var body: [String] = []
                index += 1
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    if candidate.hasPrefix(fence) { index += 1; break }
                    body.append(lines[index])
                    index += 1
                }
                output.append(renderCodeBlock(body, language: language, baseFont: baseFont))
                output.append(NSAttributedString(string: "\n"))
                continue
            }

            if let parsed = MarkdownTable.table(in: lines, startingAt: index) {
                output.append(renderTable(parsed.table,
                                          baseFont: baseFont,
                                          linkColor: linkColor,
                                          assetBaseURL: assetBaseURL,
                                          imageMaxWidth: imageMaxWidth))
                output.append(NSAttributedString(string: "\n"))
                index += parsed.lineCount
                continue
            }

            if trimmed.hasPrefix("#") {
                let hashes = trimmed.prefix(while: { $0 == "#" }).count
                let text = String(trimmed.dropFirst(hashes)).trimmingCharacters(in: .whitespaces)
                output.append(renderHeading(text,
                                            level: min(hashes, 6),
                                            baseFont: baseFont,
                                            linkColor: linkColor,
                                            assetBaseURL: assetBaseURL,
                                            imageMaxWidth: imageMaxWidth))
                output.append(NSAttributedString(string: "\n"))
                index += 1
                continue
            }

            if isHorizontalRule(trimmed) {
                output.append(renderHorizontalRule())
                output.append(NSAttributedString(string: "\n"))
                index += 1
                continue
            }

            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    guard candidate.hasPrefix(">") else { break }
                    quoteLines.append(String(candidate.dropFirst()).trimmingCharacters(in: .whitespaces))
                    index += 1
                }
                output.append(renderQuote(quoteLines,
                                          baseFont: baseFont,
                                          linkColor: linkColor,
                                          assetBaseURL: assetBaseURL,
                                          imageMaxWidth: imageMaxWidth))
                output.append(NSAttributedString(string: "\n"))
                continue
            }

            if let item = listItem(in: trimmed) {
                var items: [ListItem] = [item]
                let ordered = item.ordered
                var cursor = index + 1
                while cursor < lines.count {
                    let candidate = lines[cursor].trimmingCharacters(in: .whitespaces)
                    guard let next = listItem(in: candidate), next.ordered == ordered else { break }
                    items.append(next)
                    cursor += 1
                }
                index = cursor
                output.append(renderList(items,
                                         baseFont: baseFont,
                                         linkColor: linkColor,
                                         assetBaseURL: assetBaseURL,
                                         imageMaxWidth: imageMaxWidth))
                output.append(NSAttributedString(string: "\n"))
                continue
            }

            var paragraph: [String] = []
            while index < lines.count {
                let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                if candidate.isEmpty || candidate.hasPrefix("#") || candidate.hasPrefix(">")
                    || candidate.hasPrefix("```") || candidate.hasPrefix("~~~")
                    || isHorizontalRule(candidate) || listItem(in: candidate) != nil
                    || MarkdownTable.table(in: lines, startingAt: index) != nil {
                    break
                }
                paragraph.append(lines[index])
                index += 1
            }
            output.append(renderInline(paragraph.joined(separator: "\n"),
                                       baseFont: baseFont,
                                       linkColor: linkColor,
                                       assetBaseURL: assetBaseURL,
                                       imageMaxWidth: imageMaxWidth))
            output.append(NSAttributedString(string: "\n"))
        }

        return output
    }

    // MARK: - Block rendering

    private struct ListItem {
        let marker: String
        let text: String
        let ordered: Bool
    }

    private static func renderHeading(_ text: String,
                                      level: Int,
                                      baseFont: NSFont,
                                      linkColor: NSColor,
                                      assetBaseURL: URL?,
                                      imageMaxWidth: CGFloat) -> NSAttributedString {
        let size = MarkdownTypeScale.headingSize(level: level, basePointSize: baseFont.pointSize)
        let body = renderInline(text,
                                baseFont: baseFont,
                                linkColor: linkColor,
                                assetBaseURL: assetBaseURL,
                                imageMaxWidth: imageMaxWidth)
        let result = NSMutableAttributedString(attributedString: body)
        result.addAttributes([.font: NSFont.boldSystemFont(ofSize: size), .foregroundColor: NSColor.labelColor],
                              range: NSRange(location: 0, length: result.length))
        return result
    }

    private static func renderQuote(_ lines: [String],
                                    baseFont: NSFont,
                                    linkColor: NSColor,
                                    assetBaseURL: URL?,
                                    imageMaxWidth: CGFloat) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for (offset, line) in lines.enumerated() {
            let body = renderInline(line,
                                    baseFont: baseFont,
                                    linkColor: linkColor,
                                    assetBaseURL: assetBaseURL,
                                    imageMaxWidth: imageMaxWidth)
            result.append(NSAttributedString(string: "▎ ", attributes: [
                .font: baseFont,
                .foregroundColor: NSColor.tertiaryLabelColor
            ]))
            let mutable = NSMutableAttributedString(attributedString: body)
            mutable.addAttributes([.foregroundColor: NSColor.secondaryLabelColor],
                                   range: NSRange(location: 0, length: mutable.length))
            result.append(mutable)
            if offset < lines.count - 1 {
                result.append(NSAttributedString(string: "\n"))
            }
        }
        return result
    }

    private static func renderList(_ items: [ListItem],
                                   baseFont: NSFont,
                                   linkColor: NSColor,
                                   assetBaseURL: URL?,
                                   imageMaxWidth: CGFloat) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for (offset, item) in items.enumerated() {
            let bullet = item.ordered ? "\(offset + 1)." : "•"
            result.append(NSAttributedString(string: "\(bullet)  ", attributes: [
                .font: baseFont,
                .foregroundColor: NSColor.tertiaryLabelColor
            ]))
            result.append(renderInline(item.text,
                                       baseFont: baseFont,
                                       linkColor: linkColor,
                                       assetBaseURL: assetBaseURL,
                                       imageMaxWidth: imageMaxWidth))
            if offset < items.count - 1 {
                result.append(NSAttributedString(string: "\n"))
            }
        }
        return result
    }

    private static func renderTable(_ table: MarkdownTable,
                                    baseFont: NSFont,
                                    linkColor: NSColor,
                                    assetBaseURL: URL?,
                                    imageMaxWidth: CGFloat) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let textTable = NSTextTable()
        textTable.numberOfColumns = table.columnCount
        textTable.layoutAlgorithm = .automatic
        textTable.collapsesBorders = true
        textTable.hidesEmptyCells = false

        let headerFill = NSColor.labelColor.withAlphaComponent(0.07)
        let headerFont = NSFont.boldSystemFont(ofSize: baseFont.pointSize)
        let borderColor = NSColor.labelColor.withAlphaComponent(0.18)

        for row in 0..<table.rowCount {
            for column in 0..<table.columnCount {
                let block = NSTextTableBlock(table: textTable,
                                             startingRow: row,
                                             rowSpan: 1,
                                             startingColumn: column,
                                             columnSpan: 1)
                block.backgroundColor = row == 0 ? headerFill : nil
                block.setBorderColor(borderColor)
                for edge in [NSRectEdge.minX, .maxX, .minY, .maxY] {
                    block.setWidth(1,
                                   type: .absoluteValueType,
                                   for: .border,
                                   edge: edge)
                    block.setWidth(6,
                                   type: .absoluteValueType,
                                   for: .padding,
                                   edge: edge)
                }

                let paragraph = NSMutableParagraphStyle()
                paragraph.textBlocks = [block]
                paragraph.alignment = textAlignment(for: table.alignments[column])
                paragraph.lineSpacing = 2

                let text = table.cell(row: row, column: column)
                let cell = NSMutableAttributedString(
                    attributedString: renderInline(text.isEmpty ? " " : text,
                                                   baseFont: baseFont,
                                                   linkColor: linkColor,
                                                   assetBaseURL: assetBaseURL,
                                                   imageMaxWidth: imageMaxWidth)
                )
                let fullRange = NSRange(location: 0, length: cell.length)
                if row == 0, fullRange.length > 0 {
                    cell.addAttribute(.font, value: headerFont, range: fullRange)
                }
                cell.addAttributes([.paragraphStyle: paragraph,
                                    .vNotesTableBlock: true],
                                   range: fullRange)
                result.append(cell)
                result.append(NSAttributedString(string: "\n",
                                                 attributes: [.paragraphStyle: paragraph,
                                                              .vNotesTableBlock: true]))
            }
        }
        return result
    }

    private static func textAlignment(for alignment: MarkdownTable.Alignment) -> NSTextAlignment {
        switch alignment {
        case .none, .left: return .left
        case .center: return .center
        case .right: return .right
        }
    }

    private static func renderCodeBlock(_ lines: [String], language: String, baseFont: NSFont) -> NSAttributedString {
        let font = NSFont.monospacedSystemFont(
            ofSize: MarkdownTypeScale.codeSize(basePointSize: baseFont.pointSize),
            weight: .regular
        )

        // The language label and every code line are paragraphs of their own,
        // so the panel can add padding on the sides and spacing at the ends.
        var entries: [(text: String, attributes: [NSAttributedString.Key: Any])] = []
        if !language.isEmpty {
            entries.append((
                language.uppercased(),
                [.font: NSFont.systemFont(
                    ofSize: MarkdownTypeScale.codeLabelSize(basePointSize: baseFont.pointSize),
                    weight: .semibold
                ),
                 .foregroundColor: NSColor.tertiaryLabelColor]
            ))
        }
        for line in lines {
            entries.append((line, [.font: font, .foregroundColor: NSColor.textColor]))
        }
        if entries.isEmpty {
            entries.append(("", [.font: font, .foregroundColor: NSColor.textColor]))
        }

        let result = NSMutableAttributedString()
        for (index, entry) in entries.enumerated() {
            let style = NSMutableParagraphStyle()
            style.lineSpacing = 3
            style.headIndent = CodeBlockStyle.horizontalInset
            style.firstLineHeadIndent = CodeBlockStyle.horizontalInset
            style.tailIndent = -CodeBlockStyle.horizontalInset
            style.paragraphSpacingBefore = index == 0 ? CodeBlockStyle.blockSpacing : 0
            style.paragraphSpacing = index == entries.count - 1 ? CodeBlockStyle.blockSpacing : 0

            var attributes = entry.attributes
            attributes[.paragraphStyle] = style
            attributes[.vNotesCodeBlock] = true
            result.append(NSAttributedString(string: entry.text + "\n", attributes: attributes))
        }
        return result
    }

    private static func renderHorizontalRule() -> NSAttributedString {
        NSAttributedString(string: "───────────", attributes: [
            .font: NSFont.systemFont(ofSize: 10),
            .foregroundColor: NSColor.quaternaryLabelColor
        ])
    }

    private static func isHorizontalRule(_ line: String) -> Bool {
        let stripped = line.replacingOccurrences(of: " ", with: "")
        guard stripped.count >= 3, let marker = stripped.first else { return false }
        guard ["-", "*", "_"].contains(marker) else { return false }
        return stripped.allSatisfy { $0 == marker }
    }

    private static func listItem(in line: String) -> ListItem? {
        if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("+ ") {
            return ListItem(marker: String(line.prefix(1)), text: String(line.dropFirst(2)), ordered: false)
        }
        let digits = line.prefix(while: { $0.isNumber })
        if !digits.isEmpty {
            let after = line.dropFirst(digits.count)
            if after.hasPrefix(". ") {
                return ListItem(marker: "\(digits).", text: String(after.dropFirst(2)), ordered: true)
            }
        }
        return nil
    }

    // MARK: - Inline rendering

    public static func renderInline(_ text: String,
                                    baseFont: NSFont,
                                    linkColor: NSColor = .linkColor,
                                    assetBaseURL: URL? = nil,
                                    imageMaxWidth: CGFloat = 640) -> NSAttributedString {
        let output = NSMutableAttributedString()
        let base: [NSAttributedString.Key: Any] = [
            .font: baseFont,
            .foregroundColor: NSColor.labelColor
        ]
        appendInline(text,
                     base: base,
                     linkColor: linkColor,
                     assetBaseURL: assetBaseURL,
                     imageMaxWidth: imageMaxWidth,
                     to: output)
        return output
    }

    private enum Marker: Int {
        case code, bold, strike, highlight, link, italic, image
    }

    private struct MarkerHit {
        let marker: Marker
        let location: Int
        let length: Int
        var end: Int { location + length }
    }

    private static func appendInline(_ text: String,
                                     base: [NSAttributedString.Key: Any],
                                     linkColor: NSColor,
                                     assetBaseURL: URL?,
                                     imageMaxWidth: CGFloat,
                                     to output: NSMutableAttributedString) {
        let ns = text as NSString
        var cursor = 0
        var pending = ""

        func flush() {
            guard !pending.isEmpty else { return }
            output.append(NSAttributedString(string: pending, attributes: base))
            pending = ""
        }

        while cursor < ns.length {
            guard let hit = nextMarker(in: ns, from: cursor) else { break }
            pending += ns.substring(with: NSRange(location: cursor, length: hit.location - cursor))
            let inner = ns.substring(with: NSRange(location: hit.location, length: hit.length))

            switch hit.marker {
            case .code:
                flush()
                let codeText = String(inner.dropFirst().dropLast())
                output.append(NSAttributedString(string: codeText, attributes: base.merging([
                    .font: NSFont.monospacedSystemFont(ofSize: baseFontSize(base), weight: .regular),
                    .foregroundColor: NSColor.labelColor,
                    .backgroundColor: CodeBlockStyle.fill
                ]) { _, new in new }))
            case .bold:
                flush()
                var boldBase = base
                boldBase[.font] = NSFont.boldSystemFont(ofSize: baseFontSize(base))
                let piece = NSMutableAttributedString()
                appendInline(String(inner.dropFirst(2).dropLast(2)),
                             base: boldBase,
                             linkColor: linkColor,
                             assetBaseURL: assetBaseURL,
                             imageMaxWidth: imageMaxWidth,
                             to: piece)
                output.append(piece)
            case .strike:
                flush()
                var strikeBase = base
                strikeBase[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                let piece = NSMutableAttributedString()
                appendInline(String(inner.dropFirst(2).dropLast(2)),
                             base: strikeBase,
                             linkColor: linkColor,
                             assetBaseURL: assetBaseURL,
                             imageMaxWidth: imageMaxWidth,
                             to: piece)
                output.append(piece)
            case .highlight:
                flush()
                var highlightBase = base
                highlightBase[.backgroundColor] = MarkdownHighlightStyle.fill
                let piece = NSMutableAttributedString()
                appendInline(String(inner.dropFirst(2).dropLast(2)),
                             base: highlightBase,
                             linkColor: linkColor,
                             assetBaseURL: assetBaseURL,
                             imageMaxWidth: imageMaxWidth,
                             to: piece)
                output.append(piece)
            case .italic:
                flush()
                var italicBase = base
                italicBase[.font] = italicFont(baseFontSize(base))
                let piece = NSMutableAttributedString()
                appendInline(String(inner.dropFirst().dropLast()),
                             base: italicBase,
                             linkColor: linkColor,
                             assetBaseURL: assetBaseURL,
                             imageMaxWidth: imageMaxWidth,
                             to: piece)
                output.append(piece)
            case .link:
                flush()
                let raw = String(inner)
                let title = linkTitle(in: raw) ?? raw
                var linkBase = base
                linkBase[.foregroundColor] = linkColor
                linkBase[.underlineStyle] = NSUnderlineStyle.single.rawValue
                if let url = linkURL(in: raw) {
                    linkBase[.link] = url
                }
                output.append(NSAttributedString(string: title, attributes: linkBase))
            case .image:
                flush()
                let raw = String(inner)
                if let fragment = imageFragment(raw,
                                                base: base,
                                                assetBaseURL: assetBaseURL,
                                                maxWidth: imageMaxWidth) {
                    output.append(fragment)
                } else if MarkdownImage.isRemote(raw),
                          let parts = MarkdownImage.parts(in: raw),
                          let remote = URL(string: parts.path),
                          let link = MarkdownImage.saveLink(for: remote, alt: parts.alt) {
                    // A clickable action, so it reads like a link. Nothing is
                    // fetched until the click.
                    var actionBase = base
                    actionBase[.foregroundColor] = linkColor
                    actionBase[.underlineStyle] = NSUnderlineStyle.single.rawValue
                    actionBase[.link] = link
                    output.append(NSAttributedString(
                        string: MarkdownImage.placeholderText(for: raw),
                        attributes: actionBase
                    ))
                } else {
                    let exists = MarkdownImage.localFileExists(raw, baseURL: assetBaseURL)
                    let text = MarkdownImage.placeholderText(for: raw, fileExists: exists)
                    var fallbackBase = base
                    fallbackBase[.foregroundColor] = NSColor.secondaryLabelColor
                    if !exists,
                       let parts = MarkdownImage.parts(in: raw),
                       let link = MarkdownImage.locateLink(path: parts.path,
                                                           alt: parts.alt) {
                        // A missing local file is actionable: pick it again.
                        fallbackBase[.foregroundColor] = linkColor
                        fallbackBase[.underlineStyle] = NSUnderlineStyle.single.rawValue
                        fallbackBase[.link] = link
                        output.append(NSAttributedString(
                            string: text + " — Locate file…",
                            attributes: fallbackBase
                        ))
                    } else {
                        output.append(NSAttributedString(string: text,
                                                         attributes: fallbackBase))
                    }
                }
            }

            cursor = hit.end
        }

        pending += ns.substring(from: cursor)
        flush()
    }

    /// Finds the earliest inline marker at or after `from`.
    private static func nextMarker(in ns: NSString, from: Int) -> MarkerHit? {
        guard from < ns.length else { return nil }
        let searchRange = NSRange(location: from, length: ns.length - from)
        var candidates: [MarkerHit] = []

        func find(_ needle: String, in range: NSRange) -> NSRange? {
            let result = ns.range(of: needle, options: .literal, range: range)
            return result.location == NSNotFound ? nil : result
        }

        if let open = find("`", in: searchRange),
           let close = find("`", in: NSRange(location: open.location + 1, length: ns.length - open.location - 1)) {
            candidates.append(MarkerHit(marker: .code, location: open.location, length: close.upperBound - open.location))
        }

        if let open = find("**", in: searchRange),
           let close = find("**", in: NSRange(location: open.location + 2, length: ns.length - open.location - 2)) {
            candidates.append(MarkerHit(marker: .bold, location: open.location, length: close.upperBound - open.location))
        }

        if let open = find("~~", in: searchRange),
           let close = find("~~", in: NSRange(location: open.location + 2, length: ns.length - open.location - 2)) {
            candidates.append(MarkerHit(marker: .strike, location: open.location, length: close.upperBound - open.location))
        }

        if let open = find("==", in: searchRange),
           let close = find("==", in: NSRange(location: open.location + 2, length: ns.length - open.location - 2)),
           close.location > open.location + 2 {
            candidates.append(MarkerHit(marker: .highlight, location: open.location, length: close.upperBound - open.location))
        }

        if let open = find("*", in: searchRange), open.location + 1 < ns.length, ns.character(at: open.location + 1) != 42,
           let close = find("*", in: NSRange(location: open.location + 1, length: ns.length - open.location - 1)) {
            candidates.append(MarkerHit(marker: .italic, location: open.location, length: close.upperBound - open.location))
        }

        if let open = find("[", in: searchRange),
           let close = find("]", in: NSRange(location: open.location + 1, length: ns.length - open.location - 1)) {
            let parenStart = close.location + 1
            if parenStart < ns.length, ns.character(at: parenStart) == 40,
               let end = find(")", in: NSRange(location: parenStart + 1, length: ns.length - parenStart - 1)) {
                // `![alt](path)` is an image; the `!` belongs to the marker.
                let isImage = open.location > from
                    && ns.character(at: open.location - 1) == 33
                let marker: Marker = isImage ? .image : .link
                let location = isImage ? open.location - 1 : open.location
                candidates.append(MarkerHit(marker: marker,
                                            location: location,
                                            length: end.upperBound - location))
            }
        }

        return candidates.min { lhs, rhs in
            if lhs.location == rhs.location { return lhs.marker.rawValue < rhs.marker.rawValue }
            return lhs.location < rhs.location
        }
    }

    private static func linkTitle(in raw: String) -> String? {
        guard let open = raw.firstIndex(of: "["), let close = raw.range(of: "](") else { return nil }
        let title = String(raw[raw.index(after: open)..<close.lowerBound])
        return title.isEmpty ? nil : title
    }

    private static func linkURL(in raw: String) -> URL? {
        guard let open = raw.range(of: "]("),
              let close = raw.range(of: ")", options: .backwards) else { return nil }
        let target = String(raw[open.upperBound..<close.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: target),
              let scheme = url.scheme?.lowercased(),
              ["http", "https", "mailto"].contains(scheme) else { return nil }
        return url
    }

    // MARK: - Images

    private static func imageFragment(_ raw: String,
                                      base: [NSAttributedString.Key: Any],
                                      assetBaseURL: URL?,
                                      maxWidth: CGFloat) -> NSAttributedString? {
        guard let parts = MarkdownImage.parts(in: raw),
              let fileURL = MarkdownImage.fileURL(path: parts.path, baseURL: assetBaseURL),
              let image = NSImage(contentsOf: fileURL),
              image.size.width > 0,
              image.size.height > 0 else { return nil }

        let scale = min(1, maxWidth / image.size.width)
        let size = NSSize(width: (image.size.width * scale).rounded(),
                          height: (image.size.height * scale).rounded())
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(origin: .zero, size: size)

        let fragment = NSMutableAttributedString(attachment: attachment)
        fragment.addAttributes(base, range: NSRange(location: 0, length: fragment.length))
        // VoiceOver should say what the picture is, and the preview menu needs
        // the file behind it.
        image.accessibilityDescription = parts.alt.isEmpty ? nil : parts.alt
        fragment.addAttribute(.vNotesImagePath,
                              value: fileURL.path,
                              range: NSRange(location: 0, length: fragment.length))
        return fragment
    }

    private static func baseFontSize(_ attributes: [NSAttributedString.Key: Any]) -> CGFloat {
        if let font = attributes[.font] as? NSFont { return font.pointSize }
        return NSFont.systemFont(ofSize: 13).pointSize
    }

    private static func italicFont(_ size: CGFloat) -> NSFont {
        let descriptor = NSFont.systemFont(ofSize: size).fontDescriptor.withSymbolicTraits(.italic)
        return NSFont(descriptor: descriptor, size: size) ?? NSFont.systemFont(ofSize: size)
    }
}

/// The document type scale, anchored to Apple's text styles at a 13 pt body.
///
/// At the default 13 pt body this gives H1 26, H2 22, H3 17, H4 15, and
/// H5/H6 13. Other body sizes scale the same ratios, and nothing falls below
/// 10 pt. [HIG Typography]
enum MarkdownTypeScale {
    private static let headingRatios: [CGFloat] = [
        26.0 / 13.0, // Large Title
        22.0 / 13.0, // Title 1
        17.0 / 13.0, // Title 2
        15.0 / 13.0, // Title 3
        13.0 / 13.0, // Headline
        13.0 / 13.0  // Headline
    ]

    static func headingSize(level: Int, basePointSize: CGFloat) -> CGFloat {
        let index = min(max(level, 1), headingRatios.count) - 1
        return max(10, (basePointSize * headingRatios[index]).rounded())
    }

    static func codeSize(basePointSize: CGFloat) -> CGFloat {
        max(10, basePointSize - 1)
    }

    static func codeLabelSize(basePointSize: CGFloat) -> CGFloat {
        max(10, min(11, basePointSize - 4))
    }
}
