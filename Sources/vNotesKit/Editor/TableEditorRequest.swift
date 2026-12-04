import Foundation

/// What the table sheet should do when it opens.
public struct TableEditorRequest: Identifiable {
    public enum Mode: Equatable {
        case insert
        case edit
    }

    public let id = UUID()
    public let mode: Mode
    public let table: MarkdownTable
    /// The character range to replace. An insertion uses a zero-length range
    /// at the caret or the right-click point.
    public let range: NSRange

    public init(mode: Mode, table: MarkdownTable, range: NSRange) {
        self.mode = mode
        self.table = table
        self.range = range
    }

    public var title: String {
        mode == .insert ? "Insert Table" : "Edit Table"
    }
}
