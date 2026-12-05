import AppKit
import XCTest
@testable import vNotesKit

@MainActor
final class MarkdownTableTests: XCTestCase {
    func testNewTableHasThreeColumnsAndTwoBodyRows() {
        let table = MarkdownTable.new
        XCTAssertEqual(table.columnCount, 3)
        XCTAssertEqual(table.rowCount, 3)
        XCTAssertEqual(table.rows.count, 2)
    }

    func testParsesHeaderBodyAndAlignment() throws {
        let source = """
        | Name | Qty | Price |
        | :--- | :---: | ---: |
        | Apple | 2 | 1.50 |
        | Pear | 1 | 2.00 |
        """

        let located = try XCTUnwrap(MarkdownTable.table(in: source, containing: 1))
        XCTAssertEqual(located.table.headers, ["Name", "Qty", "Price"])
        XCTAssertEqual(located.table.rows, [["Apple", "2", "1.50"], ["Pear", "1", "2.00"]])
        XCTAssertEqual(located.table.alignments, [.left, .center, .right])
    }

    func testRoundTripsThroughMarkdown() throws {
        let original = MarkdownTable(
            headers: ["Name", "Qty", "Price"],
            rows: [["Apple", "2", "1.50"], ["Pear", "1", "2.00"]],
            alignments: [.left, .center, .right]
        )

        let markdown = original.markdown
        let parsed = try XCTUnwrap(MarkdownTable.table(in: markdown, containing: 1))
        XCTAssertEqual(parsed.table, original)
    }

    func testFindsOnlyTheTableUnderTheCaret() throws {
        let source = """
        Before

        | A | B |
        | --- | --- |
        | 1 | 2 |

        After
        """

        let located = try XCTUnwrap(MarkdownTable.table(in: source, containing: 20))
        let range = located.range
        XCTAssertEqual((source as NSString).substring(with: range),
                       "| A | B |\n| --- | --- |\n| 1 | 2 |")

        XCTAssertNil(MarkdownTable.table(in: source, containing: 2))
        XCTAssertNil(MarkdownTable.table(in: source, containing: 50))
    }

    func testEscapedPipesStayInsideOneCell() throws {
        let source = """
        | A\\|B | C |
        | --- | --- |
        | x | y |
        """

        let located = try XCTUnwrap(MarkdownTable.table(in: source, containing: 1))
        XCTAssertEqual(located.table.headers, ["A|B", "C"])

        let markdown = located.table.markdown
        XCTAssertTrue(markdown.contains("A\\|B"))
        XCTAssertEqual(MarkdownTable.table(in: markdown, containing: 1)?.table,
                       located.table)
    }

    func testInsertAndDeleteRows() {
        var table = MarkdownTable(headers: ["A"], rows: [["1"], ["2"]])

        table.insertRow(after: 0)
        XCTAssertEqual(table.rows, [[""], ["1"], ["2"]])

        table.insertRow(before: 2)
        XCTAssertEqual(table.rows, [[""], [""], ["1"], ["2"]])

        table.deleteRow(at: 2)
        XCTAssertEqual(table.rows, [[""], ["1"], ["2"]])
        XCTAssertEqual(table.rowCount, 4)
    }

    func testInsertAndDeleteColumns() {
        var table = MarkdownTable(headers: ["A", "B"],
                                  rows: [["1", "2"]],
                                  alignments: [.left, .center])

        table.insertColumn(after: 0)
        XCTAssertEqual(table.headers, ["A", "", "B"])
        XCTAssertEqual(table.rows, [["1", "", "2"]])
        XCTAssertEqual(table.alignments, [.left, .none, .center])

        table.insertColumn(before: 0)
        XCTAssertEqual(table.headers, ["", "A", "", "B"])
        XCTAssertEqual(table.rows, [["", "1", "", "2"]])

        table.deleteColumn(at: 1)
        XCTAssertEqual(table.headers, ["", "", "B"])
        XCTAssertEqual(table.rows, [["", "", "2"]])
        XCTAssertEqual(table.alignments, [.none, .none, .center])
    }

    func testTableCannotLoseItsLastColumn() {
        var table = MarkdownTable(headers: ["Only"])
        table.deleteColumn(at: 0)
        XCTAssertEqual(table.columnCount, 1)
    }

    func testPreviewKeepsTableParagraphStyles() throws {
        let source = """
        | A | B |
        | --- | --- |
        | 1 | 2 |
        """
        let content = MarkdownPreviewContent.make(source: source,
                                                  baseFont: .systemFont(ofSize: 13),
                                                  linkColor: .linkColor)
        let style = try XCTUnwrap(content.attributedString.attribute(
            .paragraphStyle, at: 0, effectiveRange: nil
        ) as? NSParagraphStyle)
        XCTAssertFalse(style.textBlocks.isEmpty)
    }

    func testPreviewKeepsTableStylesAfterHeadingAndParagraph() throws {
        let source = """
        # Water Use at Home

        Water adds up in small places.

        | Use | Litres |
        | --- | --- |
        | Shower | 40 |
        | Dishwasher | 12 |
        """
        let content = MarkdownPreviewContent.make(source: source,
                                                  baseFont: .systemFont(ofSize: 13),
                                                  linkColor: .linkColor)
        let range = (content.attributedString.string as NSString).range(of: "Shower")
        XCTAssertNotEqual(range.location, NSNotFound)
        let style = try XCTUnwrap(content.attributedString.attribute(
            .paragraphStyle, at: range.location, effectiveRange: nil
        ) as? NSParagraphStyle)
        XCTAssertFalse(style.textBlocks.isEmpty)
    }

    func testTableAfterParagraphStillRendersAsATable() throws {
        let source = """
        Text
        | A | B |
        | --- | --- |
        | 1 | 2 |
        """
        let rendered = MarkdownRenderer.render(source, baseFont: .systemFont(ofSize: 13))
        let range = (rendered.string as NSString).range(of: "A")
        XCTAssertNotEqual(range.location, NSNotFound)
        XCTAssertNotNil(rendered.attribute(.vNotesTableBlock,
                                           at: range.location,
                                           effectiveRange: nil))
    }

    func testHTMLRendersSemanticTable() {
        let source = """
        | Name | Qty |
        | :--- | ---: |
        | Apple | 2 |
        """

        let html = MarkdownHTMLRenderer.render(source,
                                               title: "Table",
                                               baseFont: .systemFont(ofSize: 13),
                                               contentWidth: nil,
                                               linkColor: .linkColor)
        XCTAssertTrue(html.contains("<table>"))
        XCTAssertTrue(html.contains("<th class=\"align-left\">Name</th>"))
        XCTAssertTrue(html.contains("<th class=\"align-right\">Qty</th>"))
        XCTAssertTrue(html.contains("<td class=\"align-left\">Apple</td>"))
        XCTAssertTrue(html.contains("<td class=\"align-right\">2</td>"))
    }
}
