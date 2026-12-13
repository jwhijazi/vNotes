import AppKit
import Combine

/// Drives find/replace inside the `NSTextView` editor.
@MainActor
public final class EditorController: ObservableObject {
    @Published public var findVisible = false
    @Published public var findQuery = ""
    @Published public var replaceQuery = ""
    @Published public var caseSensitive = false
    @Published public var wrapAround = true
    @Published public var statusMessage = ""
    @Published public var matchCount = 0
    /// 1-based position of the selected match, or 0 when the selection is not a match.
    @Published public var currentMatchIndex = 0
    /// Bumped whenever the find bar should grab focus (e.g. Cmd-F pressed again).
    @Published public var focusRequest = 0
    /// Set when the bar is restored at launch, so it does not steal focus.
    public var suppressFindFocusOnAppear = false
    /// True while the rendered Markdown preview is the find target.
    @Published public private(set) var isPreviewActive = false
    /// The current selection in the source editor, or empty when there is none.
    @Published public private(set) var selectedText = ""
    /// The source range of the current selection. Used by the Assistant to
    /// replace the selection later.
    @Published public private(set) var selectedRange = NSRange(location: 0, length: 0)
    /// The table sheet to show, if any. The editor view owns the presentation.
    @Published public var tableEditorRequest: TableEditorRequest?
    /// A selection action from the editor context menu. `ContentView` opens
    /// the Assistant and the panel consumes the request.
    @Published var assistantSelectionRequest: AssistantSelectionRequest?

    private weak var textView: NSTextView?
    private weak var previewTextView: NSTextView?
    private var pendingMatch: (query: String, content: String, line: Int?)?
    private var pendingFocus: (documentID: UUID, content: String)?
    /// Where the caret was when the find bar opened. Typing a query searches
    /// from here instead of walking forward with every keystroke.
    private var findAnchor: Int?

    public init() {}

    /// Shows the find bar and moves focus into the search field.
    public func showFindBar() {
        findAnchor = activeTextView?.selectedRange().location
        findVisible = true
        focusRequest += 1
    }

    /// Hides the find bar and hands focus back to the editor or preview.
    public func dismissFindBar() {
        findVisible = false
        statusMessage = ""
        currentMatchIndex = 0
        findAnchor = nil
        if let activeTextView, activeTextView.window != nil {
            activeTextView.window?.makeFirstResponder(activeTextView)
        }
    }

    public func attach(_ textView: NSTextView) {
        if self.textView !== textView {
            self.textView = textView
            refreshMatchCount()
        }
        updateSelection(from: textView)
        applyPendingMatchIfPossible()
        applyFocusIfPossible()
    }

    /// Uses the rendered preview as the find target. The preview is read-only,
    /// so find selects matches but replace stays in the source editor.
    public func attachPreview(_ textView: NSTextView) {
        if previewTextView !== textView {
            previewTextView = textView
            clearSelection()
            if !isPreviewActive {
                isPreviewActive = true
            }
            refreshMatchCount()
        }
        applyPendingMatchIfPossible()
    }

    public func detachPreview(_ textView: NSTextView) {
        guard previewTextView === textView else { return }
        previewTextView = nil
        isPreviewActive = false
        clearSelection()
        refreshMatchCount()
    }

    /// The view the find bar searches: the preview while it is shown,
    /// otherwise the source editor.
    private var activeTextView: NSTextView? {
        previewTextView ?? textView
    }

    /// Moves focus into the editor after a new note or an explicit switch.
    /// The request waits for the text view that belongs to this document.
    public func requestFocus(for documentID: UUID, content: String) {
        pendingFocus = (documentID, content)
        applyFocusIfPossible()
    }

    public func detach(_ textView: NSTextView) {
        if self.textView === textView {
            self.textView = nil
            clearSelection()
            refreshMatchCount()
        }
    }

    // MARK: - Selection

    /// Keeps the Assistant's context in sync with the source editor.
    public func updateSelection(from textView: NSTextView) {
        let range = textView.selectedRange()
        let text = textView.string as NSString
        let safe = NSIntersectionRange(range, NSRange(location: 0, length: text.length))
        let selected = safe.length > 0 ? text.substring(with: safe) : ""

        if selectedRange != safe {
            selectedRange = safe
        }
        if selectedText != selected {
            selectedText = selected
        }
    }

    private func clearSelection() {
        if selectedRange.length != 0 {
            selectedRange = NSRange(location: 0, length: 0)
        }
        if !selectedText.isEmpty {
            selectedText = ""
        }
    }

    /// Feeds the Assistant the text selected in the rendered preview.
    ///
    /// Only the text crosses over. The preview's offsets are rendered-text
    /// offsets, not Markdown offsets, so `selectedRange` stays empty: Replace
    /// must never run against a range that means something else in the source.
    func updatePreviewSelection(from textView: NSTextView) {
        guard previewTextView === textView else { return }
        let range = textView.selectedRange()
        let text = textView.string as NSString
        let safe = NSIntersectionRange(range, NSRange(location: 0, length: text.length))
        let selected = safe.length > 0 ? text.substring(with: safe) : ""

        if selectedText != selected {
            selectedText = selected
        }
        if selectedRange.length != 0 {
            selectedRange = NSRange(location: 0, length: 0)
        }
    }

    // MARK: - Assistant edits

    /// True when a source editor is attached. The Assistant uses this to
    /// disable Insert and Replace while Markdown preview is showing.
    var canEdit: Bool {
        textView != nil
    }

    func beginAssistantSelection(_ action: AssistantSelectionAction) {
        guard !selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        assistantSelectionRequest = AssistantSelectionRequest(action: action)
    }

    /// Inserts an answer at the caret as one undoable edit. Blank lines are
    /// added only when needed so the answer does not run into the note text.
    @discardableResult
    func insertAssistantAnswer(_ text: String) -> Bool {
        guard let textView, textView.isEditable else { return false }
        let answer = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty else { return false }

        let caret = textView.selectedRange().location
        let source = textView.string as NSString
        let before = caret > 0
            ? source.substring(with: NSRange(location: caret - 1, length: 1))
            : ""
        let after = caret < source.length
            ? source.substring(with: NSRange(location: caret, length: 1))
            : ""
        let prefix = (before.isEmpty || before == "\n") ? "" : "\n\n"
        let suffix = (after.isEmpty || after == "\n") ? "\n" : "\n\n"
        let insertion = prefix + answer + suffix

        textView.insertText(insertion,
                            replacementRange: NSRange(location: caret, length: 0))
        textView.undoManager?.setActionName("Insert Assistant Answer")
        textView.window?.makeFirstResponder(textView)
        return true
    }

    /// Replaces the current selection with an answer as one undoable edit.
    @discardableResult
    func replaceSelection(withAssistantAnswer text: String) -> Bool {
        guard let textView, textView.isEditable else { return false }
        let selection = textView.selectedRange()
        guard selection.length > 0 else { return false }
        let answer = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty else { return false }

        textView.insertText(answer, replacementRange: selection)
        textView.undoManager?.setActionName("Replace Selection with Assistant Answer")
        textView.window?.makeFirstResponder(textView)
        return true
    }

    // MARK: - Caret

    /// Where the caret is in the editor, as an offset into the text.
    ///
    /// Returns 0 when no text view is attached, so reading from the start of
    /// the note is the safe fallback.
    public var caretOffset: Int {
        textView?.selectedRange().location ?? 0
    }

    /// The text from the caret to the end of the note.
    ///
    /// Used to read a note from where the caret is. When the caret sits at the
    /// end of the note there is nothing after it, so the whole note is
    /// returned instead. That is the common case: a freshly opened note puts
    /// the caret at the end.
    public func textFromCaretToEnd() -> String {
        guard let textView else { return "" }
        let ns = textView.string as NSString
        let start = min(caretOffset, ns.length)
        if start >= ns.length {
            return ns.substring(from: 0)
        }
        return ns.substring(from: start)
    }

    /// The rendered preview from the reading bar to the end, with the code
    /// block ranges to keep silent. Nil when the preview is not on screen.
    /// With no reading bar, the whole preview is spoken.
    struct PreviewSpeechText {
        let text: String
        let codeBlockRanges: [NSRange]
    }

    var previewSpeechText: PreviewSpeechText? {
        guard let preview = previewTextView as? LinkPreviewTextView else { return nil }
        let ns = preview.string as NSString
        guard ns.length > 0 else { return nil }

        var start = preview.readPositionOffset.map { min(max(0, $0), ns.length) } ?? 0
        // A click in the empty space below the text lands at the end. Reading
        // from the end would say nothing, so use the whole note instead.
        if start >= ns.length { start = 0 }

        let sourceRange = NSRange(location: start, length: ns.length - start)
        let skipped = preview.codeBlockRanges.compactMap { range -> NSRange? in
            let hit = NSIntersectionRange(range, sourceRange)
            guard hit.length > 0 else { return nil }
            return NSRange(location: hit.location - start, length: hit.length)
        }
        return PreviewSpeechText(text: ns.substring(with: sourceRange),
                                 codeBlockRanges: skipped)
    }

    // MARK: - Images

    /// Inserts `![alt](path)` at the caret, or at `index`, as one undoable
    /// edit, separated from the surrounding blocks the same way a table is.
    @discardableResult
    public func insertImageMarkdown(alt: String, path: String, at index: Int? = nil) -> Bool {
        guard let textView, textView.isEditable else { return false }
        let range = textView.selectedRange()
        let source = textView.string as NSString
        let caret = min(index ?? range.location, source.length)
        let before = caret > 0
            ? source.substring(with: NSRange(location: caret - 1, length: 1))
            : ""
        let after = caret < source.length
            ? source.substring(with: NSRange(location: caret, length: 1))
            : ""
        let prefix = (before.isEmpty || before == "\n") ? "" : "\n\n"
        let suffix = (after.isEmpty || after == "\n") ? "\n" : "\n\n"
        let cleanAlt = alt
            .replacingOccurrences(of: "[", with: "")
            .replacingOccurrences(of: "]", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let line = "![\(cleanAlt)](\(path))"
        let insertion = prefix + line + suffix

        textView.breakUndoCoalescing()
        textView.insertText(insertion, replacementRange: NSRange(location: caret, length: 0))
        textView.undoManager?.setActionName("Insert Image")
        textView.scrollRangeToVisible(textView.selectedRange())
        textView.window?.makeFirstResponder(textView)
        return true
    }

    // MARK: - Formatting

    /// Wraps the selection in `==` markers, or removes the markers around it.
    /// With no selection, inserts a pair and puts the caret between them, or
    /// removes the pair the caret sits between.
    func toggleHighlight() {
        guard let textView, textView.isEditable else { return }
        let ns = textView.string as NSString
        let selection = textView.selectedRange()
        guard selection.location != NSNotFound,
              NSMaxRange(selection) <= ns.length else { return }

        let start = selection.location
        let end = NSMaxRange(selection)
        let before = start >= 2 ? ns.substring(with: NSRange(location: start - 2, length: 2)) : ""
        let after = end + 2 <= ns.length ? ns.substring(with: NSRange(location: end, length: 2)) : ""
        let wrapped = before == "==" && after == "=="

        if selection.length == 0 {
            if wrapped {
                applyEdit(NSRange(location: start - 2, length: 4),
                          replacement: "",
                          selection: NSRange(location: start - 2, length: 0),
                          action: "Remove Highlight")
            } else {
                textView.breakUndoCoalescing()
                textView.insertText("====", replacementRange: NSRange(location: start, length: 0))
                textView.undoManager?.setActionName("Insert Highlight")
                textView.setSelectedRange(NSRange(location: start + 2, length: 0))
            }
            return
        }

        let selected = ns.substring(with: selection)
        if wrapped {
            applyEdit(NSRange(location: start - 2, length: selection.length + 4),
                      replacement: selected,
                      selection: NSRange(location: start - 2, length: selection.length),
                      action: "Remove Highlight")
        } else {
            applyEdit(selection,
                      replacement: "==" + selected + "==",
                      selection: NSRange(location: start + 2, length: selection.length),
                      action: "Highlight")
        }
    }

    private func applyEdit(_ range: NSRange,
                           replacement: String,
                           selection: NSRange,
                           action: String) {
        guard let textView else { return }
        textView.breakUndoCoalescing()
        guard textView.shouldChangeText(in: range, replacementString: replacement) else {
            return
        }
        textView.textStorage?.replaceCharacters(in: range, with: replacement)
        textView.didChangeText()
        textView.setSelectedRange(selection)
        textView.undoManager?.setActionName(action)
        textView.scrollRangeToVisible(selection)
        textView.window?.makeFirstResponder(textView)
    }

    // MARK: - Tables

    /// Opens the table sheet at the caret for a new table, or for the existing
    /// table when the caret is already inside one.
    public func beginTableInsertionAtCaret() {
        let index = caretOffset
        if let textView,
           MarkdownTable.table(in: textView.string, containing: index) != nil {
            beginTableEditing(at: index)
        } else {
            beginTableInsertion(at: index)
        }
    }

    /// Opens the table sheet at a right-click point or other text offset.
    public func beginTableInsertion(at index: Int) {
        guard let textView, textView.window != nil else { return }
        let length = (textView.string as NSString).length
        let location = min(max(0, index), length)
        tableEditorRequest = TableEditorRequest(
            mode: .insert,
            table: .new,
            range: NSRange(location: location, length: 0)
        )
    }

    /// Opens the table sheet for the existing table under the caret.
    public func beginTableEditing(at index: Int) {
        guard let textView,
              textView.window != nil,
              let located = MarkdownTable.table(in: textView.string, containing: index) else {
            return
        }
        tableEditorRequest = TableEditorRequest(
            mode: .edit,
            table: located.table,
            range: located.range
        )
    }

    /// Replaces the request range with the edited table, as one undoable edit.
    public func commitTable(_ table: MarkdownTable, for request: TableEditorRequest) {
        guard let textView else { return }

        let ns = textView.string as NSString
        let location = min(max(0, request.range.location), ns.length)
        let length = min(request.range.length, ns.length - location)
        let range = NSRange(location: location, length: length)
        let replacement: String
        switch request.mode {
        case .insert:
            replacement = insertionText(for: table, at: range, in: ns)
        case .edit:
            replacement = table.markdown
        }

        textView.breakUndoCoalescing()
        guard textView.shouldChangeText(in: range, replacementString: replacement) else {
            return
        }
        textView.textStorage?.replaceCharacters(in: range, with: replacement)
        textView.didChangeText()

        let end = location + (replacement as NSString).length
        textView.setSelectedRange(NSRange(location: end, length: 0))
        textView.scrollRangeToVisible(NSRange(location: location,
                                              length: max(1, (replacement as NSString).length)))
        textView.window?.makeFirstResponder(textView)
    }

    private func insertionText(for table: MarkdownTable,
                               at range: NSRange,
                               in source: NSString) -> String {
        var text = table.markdown
        let before = source.substring(to: range.location)
        if !before.isEmpty {
            if before.hasSuffix("\n\n") {
                // Already separated from the previous block.
            } else if before.hasSuffix("\n") {
                text = "\n" + text
            } else {
                text = "\n\n" + text
            }
        }

        let after = source.substring(from: NSMaxRange(range))
        if !after.isEmpty {
            if after.hasPrefix("\n\n") {
                // Already separated from the next block.
            } else if after.hasPrefix("\n") {
                text += "\n"
            } else {
                text += "\n\n"
            }
        }
        return text
    }

    // MARK: - Find

    public func findNext(forward: Bool = true) {
        guard let textView = activeTextView, !findQuery.isEmpty else {
            statusMessage = ""
            matchCount = 0
            currentMatchIndex = 0
            return
        }
        let current = textView.selectedRange()
        let start = forward ? NSMaxRange(current) : current.location
        guard let range = searchRange(from: start, forward: forward) else {
            matchCount = 0
            currentMatchIndex = 0
            return
        }
        textView.setSelectedRange(range)
        textView.scrollRangeToVisible(range)
        refreshMatchCount()
    }

    public func findPrevious() { findNext(forward: false) }

    public func updateQuery() {
        statusMessage = ""
        guard let textView = activeTextView, !findQuery.isEmpty else {
            matchCount = 0
            currentMatchIndex = 0
            return
        }
        let length = (textView.string as NSString).length
        let anchor = min(findAnchor ?? textView.selectedRange().location, length)
        textView.setSelectedRange(NSRange(location: anchor, length: 0))
        findNext(forward: true)
    }

    public func replaceCurrent() {
        guard previewTextView == nil else {
            statusMessage = "Switch to editing to replace"
            return
        }
        guard let textView, !findQuery.isEmpty else { return }
        let selection = textView.selectedRange()
        let ns = textView.string as NSString
        let selectedText = ns.substring(with: selection)
        let selectionMatches = caseSensitive
            ? selectedText == findQuery
            : selectedText.caseInsensitiveCompare(findQuery) == .orderedSame
        if selectionMatches, selection.length > 0 {
            replace(in: selection, with: replaceQuery, in: textView)
        } else {
            guard let range = searchRange(from: selection.location, forward: true) else {
                matchCount = 0
                currentMatchIndex = 0
                return
            }
            replace(in: range, with: replaceQuery, in: textView)
        }
        // Continue at the next match, like the native find bar does.
        findNext(forward: true)
        statusMessage = "Replaced"
    }

    public func replaceAll() {
        guard previewTextView == nil else {
            statusMessage = "Switch to editing to replace"
            return
        }
        guard let textView, !findQuery.isEmpty else { return }
        let ns = textView.string as NSString
        let options: NSString.CompareOptions = caseSensitive ? [.literal] : [.caseInsensitive, .literal]
        let matches = ns.range(of: findQuery, options: options)
        guard matches.location != NSNotFound else {
            statusMessage = "No matches"
            return
        }
        var occurrences: [NSRange] = []
        var search = NSRange(location: 0, length: ns.length)
        while search.length > 0 {
            let found = ns.range(of: findQuery, options: options, range: search)
            if found.location == NSNotFound { break }
            occurrences.append(found)
            let next = NSRange(location: found.location + found.length, length: ns.length - (found.location + found.length))
            search = next
        }
        guard !occurrences.isEmpty else { return }

        let storage = textView.textStorage
        storage?.beginEditing()
        for range in occurrences.reversed() {
            storage?.replaceCharacters(in: range, with: replaceQuery)
        }
        storage?.endEditing()
        textView.setSelectedRange(NSRange(location: occurrences.last?.location ?? 0, length: (replaceQuery as NSString).length))
        refreshMatchCount()
        statusMessage = "Replaced \(occurrences.count) occurrence\(occurrences.count == 1 ? "" : "s")"
    }

    /// Selects the first occurrence of `query` in the document (used by global search).
    public func selectFirstMatch(of query: String) {
        selectMatch(of: query, line: nil, in: activeTextView?.string ?? "")
    }

    /// Selects a match only when the attached text view holds `content`. When a
    /// search result opens a different note, the new text view is not installed
    /// yet; the request is applied as soon as it is.
    public func selectMatch(of query: String, line: Int?, in content: String) {
        guard !query.isEmpty else { return }
        pendingMatch = (query, content, line)
        applyPendingMatchIfPossible()
    }

    // MARK: - Helpers

    private func applyFocusIfPossible() {
        guard let pendingFocus,
              let textView,
              textView.window != nil,
              textView.identifier?.rawValue == pendingFocus.documentID.uuidString,
              textView.string == pendingFocus.content else { return }
        self.pendingFocus = nil
        textView.window?.makeFirstResponder(textView)
    }

    private func applyPendingMatchIfPossible() {
        guard let pendingMatch, let textView = activeTextView else { return }
        let isPreview = previewTextView != nil
        guard isPreview || textView.string == pendingMatch.content else { return }
        self.pendingMatch = nil

        let ns = textView.string as NSString
        let options: NSString.CompareOptions = [.caseInsensitive, .literal]
        var range = NSRange(location: NSNotFound, length: 0)

        // Source line numbers do not map onto the rendered preview. The
        // preview finds the first visible occurrence instead.
        if !isPreview, let line = pendingMatch.line {
            var lineNumber = 1
            var location = 0
            while location < ns.length {
                let lineRange = ns.lineRange(for: NSRange(location: location, length: 0))
                if lineNumber == line {
                    range = ns.range(of: pendingMatch.query, options: options, range: lineRange)
                    break
                }
                location = NSMaxRange(lineRange)
                lineNumber += 1
            }
        }

        if range.location == NSNotFound {
            range = ns.range(of: pendingMatch.query, options: options)
        }
        guard range.location != NSNotFound else { return }
        textView.setSelectedRange(range)
        let target = textView
        DispatchQueue.main.async {
            target.scrollRangeToVisible(range)
            target.window?.makeFirstResponder(target)
        }
    }

    private func replace(in range: NSRange, with replacement: String, in textView: NSTextView) {
        guard let storage = textView.textStorage else { return }
        let undoManager = textView.undoManager
        undoManager?.beginUndoGrouping()
        storage.replaceCharacters(in: range, with: replacement)
        undoManager?.endUndoGrouping()
        textView.setSelectedRange(NSRange(location: range.location, length: (replacement as NSString).length))
        textView.scrollRangeToVisible(textView.selectedRange())
    }

    private func searchRange(from start: Int, forward: Bool) -> NSRange? {
        guard let textView = activeTextView else { return nil }
        let ns = textView.string as NSString
        guard ns.length > 0 else { return nil }
        let options: NSString.CompareOptions = caseSensitive ? [.literal] : [.caseInsensitive, .literal]

        let clamped = max(0, min(start, ns.length))
        var range = forward
            ? NSRange(location: clamped, length: ns.length - clamped)
            : NSRange(location: 0, length: clamped)

        var found = ns.range(of: findQuery, options: options, range: range)
        if found.location == NSNotFound && wrapAround {
            range = NSRange(location: 0, length: ns.length)
            found = ns.range(of: findQuery, options: options, range: range)
        }
        return found.location == NSNotFound ? nil : found
    }

    private func refreshMatchCount() {
        guard let textView = activeTextView, !findQuery.isEmpty else {
            if matchCount != 0 { matchCount = 0 }
            if currentMatchIndex != 0 { currentMatchIndex = 0 }
            return
        }
        let ns = textView.string as NSString
        let options: NSString.CompareOptions = caseSensitive ? [.literal] : [.caseInsensitive, .literal]
        var ranges: [NSRange] = []
        var search = NSRange(location: 0, length: ns.length)
        while search.length > 0 {
            let found = ns.range(of: findQuery, options: options, range: search)
            if found.location == NSNotFound { break }
            ranges.append(found)
            let nextLocation = NSMaxRange(found)
            search = NSRange(location: nextLocation, length: ns.length - nextLocation)
        }
        if matchCount != ranges.count { matchCount = ranges.count }
        let selection = textView.selectedRange()
        let index = ranges.firstIndex(where: { NSEqualRanges($0, selection) }).map { $0 + 1 } ?? 0
        if currentMatchIndex != index { currentMatchIndex = index }
    }
}
