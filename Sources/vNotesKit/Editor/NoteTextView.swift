import AppKit

enum NoteTableAction {
    case insert
    case edit
}

/// The source editor's text view.
///
/// It is a stock `NSTextView` with one addition: it paints the rounded panel
/// behind fenced code blocks. Everything else (undo, find, spell checking,
/// selection) stays native.
final class NoteTextView: NSTextView {
    /// Character ranges of the fenced blocks currently in the text.
    var codeBlockRanges: [NSRange] = [] {
        didSet {
            guard oldValue != codeBlockRanges else { return }
            needsDisplay = true
        }
    }

    /// Right-click table commands, routed through the editor coordinator.
    var onTableAction: ((NoteTableAction, Int) -> Void)?
    private var tableMenuIndex = 0
    private let tableMenuItemKey = "vNotes.tableMenuItem"

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        CodeBlockPanel.draw(codeBlockRanges, in: self)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard isEditable else { return super.menu(for: event) }

        let menu = super.menu(for: event) ?? NSMenu()
        let point = convert(event.locationInWindow, from: nil)
        let index = characterIndexForInsertion(at: point)
        tableMenuIndex = index
        let isInsideTable = MarkdownTable.table(in: string, containing: index) != nil
        let title = isInsideTable ? "Edit Table…" : "Insert Table…"
        let action = isInsideTable
            ? #selector(editTableFromMenu)
            : #selector(insertTableFromMenu)

        if let item = menu.items.first(where: {
            $0.representedObject as? String == tableMenuItemKey
        }) {
            item.title = title
            item.action = action
            item.target = self
            return menu
        }

        if !menu.items.isEmpty {
            menu.addItem(.separator())
        }
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = tableMenuItemKey
        item.image = NSImage(systemSymbolName: "tablecells",
                             accessibilityDescription: nil)
        menu.addItem(item)
        return menu
    }

    @objc private func insertTableFromMenu() {
        onTableAction?(.insert, tableMenuIndex)
    }

    @objc private func editTableFromMenu() {
        onTableAction?(.edit, tableMenuIndex)
    }
}
