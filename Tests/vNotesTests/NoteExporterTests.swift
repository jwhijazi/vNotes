import AppKit
import PDFKit
import XCTest
@testable import vNotesKit

@MainActor
final class NoteExporterTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesExportTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func style() -> NoteExportStyle {
        NoteExportStyle(baseFont: .systemFont(ofSize: 13),
                        contentWidth: ReadingWidth.comfortablePointWidth,
                        linkColor: .linkColor)
    }

    func testPlainTextWritesExactContent() throws {
        let content = "# Title\n\nLine one\nLine two — ünïcode"
        let url = root.appendingPathComponent("note.txt")

        try NoteExporter.write(content: content,
                               title: "Title",
                               format: .plainText,
                               to: url,
                               style: style())

        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), content)
    }

    func testHTMLUsesSemanticElementsAndEscapesText() throws {
        let source = """
        # Hello & <World>

        A **bold** and *italic* and ~~gone~~ with `code < 1` and [docs](https://example.com?a=1&b=2).

        - one
        - two

        1. first
        2. second

        > quoted
        > line two

        ---

        ```swift
        let x = 1 < 2
        ```
        """

        let html = MarkdownHTMLRenderer.render(source,
                                               title: "Hello & <World>",
                                               baseFont: .systemFont(ofSize: 13),
                                               contentWidth: ReadingWidth.comfortablePointWidth,
                                               linkColor: .linkColor)

        XCTAssertTrue(html.contains("<!DOCTYPE html>"))
        XCTAssertTrue(html.contains("<title>Hello &amp; &lt;World&gt;</title>"))
        XCTAssertTrue(html.contains("<h1>Hello &amp; &lt;World&gt;</h1>"))
        XCTAssertTrue(html.contains("<strong>bold</strong>"))
        XCTAssertTrue(html.contains("<em>italic</em>"))
        XCTAssertTrue(html.contains("<del>gone</del>"))
        XCTAssertTrue(html.contains("<code>code &lt; 1</code>"))
        XCTAssertTrue(html.contains("<a href=\"https://example.com?a=1&amp;b=2\">docs</a>"))
        XCTAssertTrue(html.contains("<ul>\n<li>one</li>\n<li>two</li>\n</ul>"))
        XCTAssertTrue(html.contains("<ol>\n<li>first</li>\n<li>second</li>\n</ol>"))
        XCTAssertTrue(html.contains("<blockquote>\n<p>quoted<br>\nline two</p>\n</blockquote>"))
        XCTAssertTrue(html.contains("<hr>"))
        XCTAssertTrue(html.contains("<div class=\"code-language\">SWIFT</div>"))
        XCTAssertTrue(html.contains("<pre><code class=\"language-swift\">let x = 1 &lt; 2</code></pre>"))
        XCTAssertTrue(html.contains("color-scheme: light"))
        XCTAssertTrue(html.contains("max-width: 933px"))
        XCTAssertFalse(html.contains("<span"))
    }

    func testHTMLLeavesInvalidLinksAsText() {
        let html = MarkdownHTMLRenderer.render("[not a link](ftp://example.com)",
                                               title: "Links",
                                               baseFont: .systemFont(ofSize: 13),
                                               contentWidth: nil,
                                               linkColor: .linkColor)

        XCTAssertFalse(html.contains("<a href"))
        XCTAssertTrue(html.contains("<p>not a link</p>"))
    }

    func testPDFWritesAPDFFile() throws {
        let table = """
        | Name | Qty |
        | --- | ---: |
        | Apple | 2 |
        | Pear | 1 |

        """
        let source = table + (1...80).map { "Line \($0) with **bold** text." }.joined(separator: "\n")
        let url = root.appendingPathComponent("note.pdf")

        try NoteExporter.write(content: source,
                               title: "Export Test",
                               format: .pdf,
                               to: url,
                               style: style())

        let data = try Data(contentsOf: url)
        XCTAssertTrue(data.starts(with: Data("%PDF".utf8)))
        XCTAssertGreaterThan(data.count, 500)
        XCTAssertGreaterThan(PDFDocument(url: url)?.pageCount ?? 0, 1)
    }

    func testSuggestedFilenameSanitizesSeparators() {
        XCTAssertEqual(NoteExporter.suggestedFilename(title: "Work/Life: Q1", format: .html),
                       "Work-Life- Q1.html")
        XCTAssertEqual(NoteExporter.suggestedFilename(title: "   ", format: .plainText),
                       "Untitled.txt")
        XCTAssertEqual(NoteExporter.suggestedFilename(title: ".hidden", format: .pdf),
                       "hidden.pdf")
    }
}
