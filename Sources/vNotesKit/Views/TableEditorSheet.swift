import SwiftUI

/// The sheet used to insert or edit a Markdown table.
///
/// Cells are ordinary text fields. Row and column controls sit at the edges,
/// and every cell also has a context menu so inserting between any two rows or
/// columns is one click away.
struct TableEditorSheet: View {
    private struct CellAddress: Hashable {
        let row: Int
        let column: Int
    }

    private let request: TableEditorRequest
    private let onCancel: () -> Void
    private let onSave: (MarkdownTable) -> Void

    @State private var table: MarkdownTable
    @State private var hoveredRow: Int?
    @FocusState private var focusedCell: CellAddress?

    private let cellWidth: CGFloat = 170
    private let cellHeight: CGFloat = 32
    private let rowControlWidth: CGFloat = 40
    private let columnControlHeight: CGFloat = 28
    private let trailingControlWidth: CGFloat = 32

    init(request: TableEditorRequest,
         onCancel: @escaping () -> Void,
         onSave: @escaping (MarkdownTable) -> Void) {
        self.request = request
        self.onCancel = onCancel
        self.onSave = onSave
        _table = State(initialValue: request.table)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            grid
            Divider()
            footer
        }
        .frame(width: 800, height: 540)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            DispatchQueue.main.async {
                focusedCell = CellAddress(row: 0, column: 0)
            }
        }
    }

    // MARK: - Chrome

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(request.title)
                    .font(.title3.weight(.semibold))
                Text("Tab moves between cells. Right-click a cell for row, column, and alignment actions.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 20)

            Text("\(table.columnCount) columns × \(table.rowCount) rows")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    private var grid: some View {
        ScrollView([.horizontal, .vertical]) {
            Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    Color.clear
                        .frame(width: rowControlWidth, height: columnControlHeight)

                    ForEach(0..<table.columnCount, id: \.self) { column in
                        columnMenu(column)
                    }

                    Button {
                        insertColumn(after: table.columnCount - 1)
                    } label: {
                        Image(systemName: "plus")
                            .font(.caption.weight(.semibold))
                            .frame(width: trailingControlWidth, height: columnControlHeight)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .help("Add a column after the last column")
                }

                GridRow {
                    rowMenu(0)
                    ForEach(0..<table.columnCount, id: \.self) { column in
                        cell(row: 0, column: column)
                    }
                    Color.clear.frame(width: trailingControlWidth, height: cellHeight)
                }

                ForEach(1..<table.rowCount, id: \.self) { row in
                    GridRow {
                        rowMenu(row)
                        ForEach(0..<table.columnCount, id: \.self) { column in
                            cell(row: row, column: column)
                        }
                        Color.clear.frame(width: trailingControlWidth, height: cellHeight)
                    }
                }
            }
            .padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                insertRow(after: table.rowCount - 1)
            } label: {
                Label("Add Row", systemImage: "plus")
            }
            .buttonStyle(.borderless)

            Button {
                insertColumn(after: table.columnCount - 1)
            } label: {
                Label("Add Column", systemImage: "plus")
            }
            .buttonStyle(.borderless)

            Spacer()

            Button("Cancel", role: .cancel) {
                onCancel()
            }
            .keyboardShortcut(.cancelAction)

            Button(request.mode == .insert ? "Insert" : "Save") {
                onSave(table)
            }
            .keyboardShortcut(.return, modifiers: .command)
            .help(request.mode == .insert
                  ? "Insert this table (Command-Return)"
                  : "Save this table (Command-Return)")
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    // MARK: - Columns

    private func columnMenu(_ column: Int) -> some View {
        Menu {
            Button("Insert Column Before") {
                insertColumn(before: column)
            }
            Button("Insert Column After") {
                insertColumn(after: column)
            }

            Divider()

            ForEach(MarkdownTable.Alignment.allCases) { alignment in
                Button {
                    setAlignment(alignment, column: column)
                } label: {
                    if table.alignments[column] == alignment {
                        Label(alignment.displayName, systemImage: "checkmark")
                    } else {
                        Text(alignment.displayName)
                    }
                }
            }

            Divider()

            Button("Delete Column", role: .destructive) {
                deleteColumn(column)
            }
            .disabled(table.columnCount <= 1)
        } label: {
            HStack(spacing: 4) {
                Text("Column \(column + 1)")
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .frame(width: cellWidth,
                   height: columnControlHeight,
                   alignment: .leading)
            .contentShape(Rectangle())
        }
        .menuIndicator(.hidden)
        .menuStyle(.borderlessButton)
        .help("Column \(column + 1) actions")
    }

    // MARK: - Rows

    private func rowMenu(_ row: Int) -> some View {
        Menu {
            if row == 0 {
                Button("Insert Row Below") {
                    insertRow(after: row)
                }
            } else {
                Button("Insert Row Above") {
                    insertRow(before: row)
                }
                Button("Insert Row Below") {
                    insertRow(after: row)
                }

                Divider()

                Button("Delete Row", role: .destructive) {
                    deleteRow(row)
                }
            }
        } label: {
            Group {
                if hoveredRow == row {
                    Image(systemName: "ellipsis")
                        .font(.caption.weight(.semibold))
                } else {
                    Text(row == 0 ? "H" : "\(row)")
                        .font(.caption.monospacedDigit().weight(row == 0 ? .semibold : .regular))
                }
            }
            .foregroundStyle(.secondary)
            .frame(width: rowControlWidth, height: cellHeight)
            .contentShape(Rectangle())
        }
        .menuIndicator(.hidden)
        .menuStyle(.borderlessButton)
        .tint(hoveredRow == row ? Palette.accent : Color.secondary)
        .onHover { hovering in
            if hovering {
                hoveredRow = row
            } else if hoveredRow == row {
                hoveredRow = nil
            }
        }
        .help(row == 0 ? "Header row actions" : "Row \(row) actions")
    }

    // MARK: - Cells

    private func cell(row: Int, column: Int) -> some View {
        let address = CellAddress(row: row, column: column)
        let isHeader = row == 0

        return TextField("", text: cellBinding(row: row, column: column))
            .textFieldStyle(.plain)
            .font(isHeader ? .body.weight(.semibold) : .body)
            .padding(.horizontal, 8)
            .frame(width: cellWidth, height: cellHeight)
            .background(isHeader
                        ? Color.primary.opacity(0.05)
                        : Color(nsColor: .textBackgroundColor))
            .overlay {
                if focusedCell == address {
                    Rectangle()
                        .strokeBorder(Palette.accent, lineWidth: 1.5)
                } else {
                    Rectangle()
                        .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5)
                }
            }
            .focused($focusedCell, equals: address)
            .onSubmit {
                moveFocus(forward: true)
            }
            .onKeyPress(keys: [.tab]) { press in
                moveFocus(forward: !press.modifiers.contains(.shift))
                return .handled
            }
            .contextMenu {
                cellActions(row: row, column: column)
            }
            .accessibilityLabel(accessibilityLabel(row: row, column: column))
    }

    @ViewBuilder
    private func cellActions(row: Int, column: Int) -> some View {
        if row > 0 {
            Button("Insert Row Above") {
                insertRow(before: row)
            }
        }
        Button("Insert Row Below") {
            insertRow(after: row)
        }

        Divider()

        Button("Insert Column Before") {
            insertColumn(before: column)
        }
        Button("Insert Column After") {
            insertColumn(after: column)
        }

        Divider()

        Menu("Align Column") {
            ForEach(MarkdownTable.Alignment.allCases) { alignment in
                Button {
                    setAlignment(alignment, column: column)
                } label: {
                    if table.alignments[column] == alignment {
                        Label(alignment.displayName, systemImage: "checkmark")
                    } else {
                        Text(alignment.displayName)
                    }
                }
            }
        }

        Divider()

        if row > 0 {
            Button("Delete Row", role: .destructive) {
                deleteRow(row)
            }
        }
        Button("Delete Column", role: .destructive) {
            deleteColumn(column)
        }
        .disabled(table.columnCount <= 1)
    }

    private func cellBinding(row: Int, column: Int) -> Binding<String> {
        Binding(
            get: { table.cell(row: row, column: column) },
            set: { table.setCell($0, row: row, column: column) }
        )
    }

    private func accessibilityLabel(row: Int, column: Int) -> String {
        let rowName = row == 0 ? "Header" : "Row \(row)"
        return "\(rowName), column \(column + 1)"
    }

    // MARK: - Focus

    private func moveFocus(forward: Bool) {
        guard let focusedCell else {
            self.focusedCell = CellAddress(row: 0, column: 0)
            return
        }

        var row = focusedCell.row
        var column = focusedCell.column

        if forward {
            column += 1
            if column >= table.columnCount {
                column = 0
                row += 1
            }
            if row >= table.rowCount {
                row = 0
            }
        } else {
            column -= 1
            if column < 0 {
                column = table.columnCount - 1
                row -= 1
            }
            if row < 0 {
                row = table.rowCount - 1
            }
        }

        self.focusedCell = CellAddress(row: row, column: column)
    }

    // MARK: - Mutations

    private func insertRow(before row: Int) {
        table.insertRow(before: row)
        clampFocus()
    }

    private func insertRow(after row: Int) {
        table.insertRow(after: row)
        clampFocus()
    }

    private func deleteRow(_ row: Int) {
        table.deleteRow(at: row)
        clampFocus()
    }

    private func insertColumn(before column: Int) {
        table.insertColumn(before: column)
        clampFocus()
    }

    private func insertColumn(after column: Int) {
        table.insertColumn(after: column)
        clampFocus()
    }

    private func deleteColumn(_ column: Int) {
        table.deleteColumn(at: column)
        clampFocus()
    }

    private func setAlignment(_ alignment: MarkdownTable.Alignment, column: Int) {
        table.setAlignment(alignment, column: column)
    }

    private func clampFocus() {
        guard let focusedCell else { return }
        let row = min(focusedCell.row, max(0, table.rowCount - 1))
        let column = min(focusedCell.column, max(0, table.columnCount - 1))
        if row != focusedCell.row || column != focusedCell.column {
            self.focusedCell = CellAddress(row: row, column: column)
        }
    }
}
