import AppKit
import XCTest
@testable import vNotesKit

@MainActor
final class TableEditorTests: XCTestCase {
    func testCommitInsertsTableAtRequestRange() {
        let controller = EditorController()
        let textView = NSTextView()
        textView.string = "Before"
        controller.attach(textView)

        let table = MarkdownTable(headers: ["A"], rows: [["1"]])
        let request = TableEditorRequest(mode: .insert,
                                         table: table,
                                         range: NSRange(location: 6, length: 0))
        controller.commitTable(table, for: request)

        XCTAssertTrue(textView.string.hasPrefix("Before\n\n"))
        XCTAssertTrue(textView.string.contains("| A"))
        XCTAssertTrue(textView.string.contains("| 1"))
        XCTAssertTrue(textView.string.contains("| --- |"))
    }

    func testCommitReplacesOnlyTheEditedTable() throws {
        let source = """
        Before

        | A |
        | --- |
        | 1 |

        After
        """
        let controller = EditorController()
        let textView = NSTextView()
        textView.string = source
        controller.attach(textView)

        let located = try XCTUnwrap(MarkdownTable.table(in: source, containing: 20))
        var table = located.table
        table.setCell("2", row: 1, column: 0)

        let request = TableEditorRequest(mode: .edit,
                                         table: located.table,
                                         range: located.range)
        controller.commitTable(table, for: request)

        XCTAssertTrue(textView.string.hasPrefix("Before\n\n| A"))
        XCTAssertTrue(textView.string.contains("| 2"))
        XCTAssertTrue(textView.string.hasSuffix("|\n\nAfter"))
        XCTAssertFalse(textView.string.contains("| 1"))
    }
}
