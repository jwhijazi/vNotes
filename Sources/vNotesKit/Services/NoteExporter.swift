import AppKit
import Foundation
import UniformTypeIdentifiers

/// The file types a note can be exported to.
public enum ExportFormat: CaseIterable {
    case pdf
    case html
    case plainText

    public var displayName: String {
        switch self {
        case .pdf: return "PDF"
        case .html: return "HTML"
        case .plainText: return "Plain Text"
        }
    }

    public var menuTitle: String { "\(displayName)…" }

    public var fileExtension: String {
        switch self {
        case .pdf: return "pdf"
        case .html: return "html"
        case .plainText: return "txt"
        }
    }

    public var contentType: UTType {
        switch self {
        case .pdf: return .pdf
        case .html: return .html
        case .plainText: return .plainText
        }
    }
}

/// The typography and link color an export uses.
public struct NoteExportStyle {
    public let baseFont: NSFont
    public let contentWidth: CGFloat?
    public let linkColor: NSColor

    public init(baseFont: NSFont,
                contentWidth: CGFloat?,
                linkColor: NSColor = .linkColor) {
        self.baseFont = baseFont
        self.contentWidth = contentWidth
        self.linkColor = linkColor
    }

    /// The current editor typography, resolved for a light export.
    @MainActor
    public static var current: NoteExportStyle {
        let prefs = Preferences.shared
        let font = prefs.useMonospacedFont
            ? NSFont.monospacedSystemFont(ofSize: prefs.fontSize, weight: .regular)
            : NSFont.systemFont(ofSize: prefs.fontSize)
        let linkColor = AccentColor.text(for: Palette.accentNSColor, isDark: false)
        return NoteExportStyle(
            baseFont: font,
            contentWidth: prefs.useComfortableReadingWidth ? ReadingWidth.comfortablePointWidth : nil,
            linkColor: linkColor
        )
    }
}

public enum NoteExportError: LocalizedError {
    case pdfCreationFailed
    case exportedFileMissing

    public var errorDescription: String? {
        switch self {
        case .pdfCreationFailed:
            return "Could not create the PDF."
        case .exportedFileMissing:
            return "The exported file was not created."
        }
    }
}

/// Writes a note as plain text, light semantic HTML, or a paginated light PDF.
@MainActor
public enum NoteExporter {
    // MARK: - Save panel

    public static func chooseDestination(title: String,
                                         format: ExportFormat) -> URL? {
        let panel = NSSavePanel()
        panel.title = "Export \(format.displayName)"
        panel.prompt = "Export"
        panel.message = "Choose where to save the exported \(format.displayName) file."
        panel.nameFieldStringValue = suggestedFilename(title: title, format: format)
        panel.allowedContentTypes = [format.contentType]
        panel.allowsOtherFileTypes = false
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false

        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }

    // MARK: - Writing

    public static func write(content: String,
                             title: String,
                             format: ExportFormat,
                             to url: URL,
                             style: NoteExportStyle,
                             assetBaseURL: URL? = nil) throws {
        switch format {
        case .plainText:
            try content.write(to: url, atomically: true, encoding: .utf8)
        case .html:
            let html = MarkdownHTMLRenderer.render(content,
                                                   title: title,
                                                   baseFont: style.baseFont,
                                                   contentWidth: style.contentWidth,
                                                   linkColor: style.linkColor,
                                                   assetBaseURL: assetBaseURL)
            try html.write(to: url, atomically: true, encoding: .utf8)
        case .pdf:
            try writePDF(content: content,
                         title: title,
                         to: url,
                         style: style,
                         assetBaseURL: assetBaseURL)
        }
    }

    static func suggestedFilename(title: String, format: ExportFormat) -> String {
        let invalid: Set<Character> = ["/", ":", "\\", "\n", "\r", "\t"]
        var name = String(title.map { invalid.contains($0) ? "-" : $0 })
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix(".") { name.removeFirst() }
        if name.isEmpty { name = "Untitled" }
        if name.count > 120 { name = String(name.prefix(120)) }
        return "\(name).\(format.fileExtension)"
    }

    // MARK: - PDF

    private static func writePDF(content: String,
                                 title: String,
                                 to url: URL,
                                 style: NoteExportStyle,
                                 assetBaseURL: URL?) throws {
        let preview = MarkdownPreviewContent.make(source: content,
                                                  baseFont: style.baseFont,
                                                  linkColor: style.linkColor,
                                                  assetBaseURL: assetBaseURL,
                                                  maxImageWidth: min(style.contentWidth ?? 640,
                                                                     612 - 108))

        let printInfo = NSPrintInfo()
        printInfo.paperSize = NSSize(width: 612, height: 792)
        printInfo.orientation = .portrait
        printInfo.leftMargin = 54
        printInfo.rightMargin = 54
        printInfo.topMargin = 54
        printInfo.bottomMargin = 54
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic
        printInfo.isHorizontallyCentered = true
        printInfo.isVerticallyCentered = false
        printInfo.jobDisposition = .save
        printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url

        let printableWidth = printInfo.paperSize.width
            - printInfo.leftMargin
            - printInfo.rightMargin
        let width = min(style.contentWidth ?? printableWidth, printableWidth)

        let textView = LinkPreviewTextView(frame: NSRect(x: 0, y: 0, width: width, height: 1))
        textView.appearance = NSAppearance(named: .aqua)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                                  height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = []
        textView.isEditable = false
        textView.isSelectable = false
        textView.isRichText = true
        textView.drawsBackground = true
        textView.backgroundColor = .white
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.containerSize = NSSize(width: width,
                                                       height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true

        textView.defaultParagraphStyle = preview.paragraphStyle
        textView.textStorage?.setAttributedString(preview.attributedString)
        textView.codeBlockRanges = preview.codeBlockRanges

        guard let container = textView.textContainer else {
            throw NoteExportError.pdfCreationFailed
        }
        textView.layoutManager?.ensureLayout(for: container)
        let used = textView.layoutManager?.usedRect(for: container) ?? .zero
        textView.frame = NSRect(x: 0, y: 0, width: width, height: max(used.height, 1))

        let operation = NSPrintOperation(view: textView, printInfo: printInfo)
        operation.jobTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Note"
            : title
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false

        guard operation.run() else {
            throw NoteExportError.pdfCreationFailed
        }
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber,
              size.intValue > 0 else {
            throw NoteExportError.exportedFileMissing
        }
    }
}
