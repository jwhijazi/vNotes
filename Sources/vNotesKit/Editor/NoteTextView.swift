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
    /// Right-click Assistant commands for a selection.
    var onAssistantAction: ((AssistantSelectionAction) -> Void)?
    /// Right-click Highlight: wraps or unwraps `==` around the selection.
    var onToggleHighlight: (() -> Void)?
    /// Pictures from the clipboard or a drag. Returns true when handled.
    var onInsertImages: (([NoteImageInput], Int?) -> Bool)?
    private var tableMenuIndex = 0
    private let tableMenuItemKey = "vNotes.tableMenuItem"
    private let assistantMenuItemKey = "vNotes.assistantMenuItem"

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

        menu.items
            .filter { $0.representedObject as? String == assistantMenuItemKey }
            .forEach { menu.removeItem($0) }

        if selectedRange().length > 0 {
            if !menu.items.isEmpty {
                menu.addItem(.separator())
            }

            let assistant = NSMenuItem(title: "Assistant", action: nil, keyEquivalent: "")
            assistant.representedObject = assistantMenuItemKey
            assistant.image = NSImage(systemSymbolName: "sparkles",
                                      accessibilityDescription: nil)

            let submenu = NSMenu()
            submenu.addItem(assistantItem("Ask Assistant", action: .ask))
            submenu.addItem(assistantItem("Explain", action: .explain))
            submenu.addItem(assistantItem("Summarize", action: .summarize))
            submenu.addItem(assistantItem("Improve Writing", action: .improve))
            assistant.submenu = submenu
            menu.addItem(assistant)
        }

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
        let highlight = NSMenuItem(title: "Highlight",
                                   action: #selector(toggleHighlightFromMenu),
                                   keyEquivalent: "")
        highlight.target = self
        highlight.image = NSImage(systemSymbolName: "highlighter",
                                  accessibilityDescription: nil)
        menu.addItem(highlight)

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

    @objc private func toggleHighlightFromMenu() {
        onToggleHighlight?()
    }

    private func assistantItem(_ title: String,
                               action: AssistantSelectionAction) -> NSMenuItem {
        let item = NSMenuItem(title: title,
                              action: #selector(assistantActionFromMenu(_:)),
                              keyEquivalent: "")
        item.target = self
        item.representedObject = action.rawValue
        return item
    }

    @objc private func assistantActionFromMenu(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let action = AssistantSelectionAction(rawValue: raw) else { return }
        onAssistantAction?(action)
    }

    // MARK: - Images

    /// Command-V. Falls back to the normal text paste when the clipboard holds
    /// no picture.
    override func paste(_ sender: Any?) {
        guard isEditable else {
            super.paste(sender)
            return
        }
        if insertImages(from: NSPasteboard.general) { return }
        super.paste(sender)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard isEditable else { return super.draggingEntered(sender) }
        return NoteImageInput.inputs(from: sender.draggingPasteboard).isEmpty
            ? super.draggingEntered(sender)
            : .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard isEditable else { return super.draggingUpdated(sender) }
        return NoteImageInput.inputs(from: sender.draggingPasteboard).isEmpty
            ? super.draggingUpdated(sender)
            : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard isEditable else { return super.performDragOperation(sender) }
        guard !NoteImageInput.inputs(from: sender.draggingPasteboard).isEmpty else {
            return super.performDragOperation(sender)
        }
        let point = convert(sender.draggingLocation, from: nil)
        let index = characterIndexForInsertion(at: point)
        return insertImages(from: sender.draggingPasteboard, at: index)
    }

    @discardableResult
    func insertImages(from pasteboard: NSPasteboard, at index: Int? = nil) -> Bool {
        let inputs = NoteImageInput.inputs(from: pasteboard)
        guard !inputs.isEmpty, let onInsertImages else { return false }
        return onInsertImages(inputs, index)
    }
}
