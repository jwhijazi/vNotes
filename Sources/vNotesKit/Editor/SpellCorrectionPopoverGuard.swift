import AppKit
import ObjectiveC

/// Keeps AppKit's spell correction popover from killing the app.
///
/// On macOS 27 the correction panel that `NSSpellChecker` shows throws an
/// Objective-C exception from inside `NSCorrectionPanel` while it intercepts
/// mouse events, which terminates the app. The crash report is in
/// ~/Library/Logs/DiagnosticReports.
///
/// Before the popover appears, the spell checker asks the text view for the
/// view that holds the misspelled word. `NSTextView` answers with a private
/// method that Swift cannot override, so the answer is replaced at runtime
/// here: the method now returns nil, the popover never appears, and the crash
/// goes with it.
///
/// Spell checking itself is untouched: the red underlines still appear, the
/// right-click menu still lists the corrections, and automatic spelling
/// correction stays enabled.
@MainActor
enum SpellCorrectionPopoverGuard {
    private static var installed = false

    static func install() {
        guard !installed else { return }
        installed = true

        let viewClass: AnyClass = NoteTextView.self
        let originalSelector = NSSelectorFromString("viewForRange:firstRect:actualRange:")
        let replacementSelector = NSSelectorFromString("vNotes_viewForRange:firstRect:actualRange:")

        guard let original = class_getInstanceMethod(viewClass, originalSelector),
              let replacement = class_getInstanceMethod(viewClass, replacementSelector) else { return }
        method_exchangeImplementations(original, replacement)
    }
}

extension NoteTextView {
    /// The replacement AppKit now calls: no view, so no popover, so no crash.
    @objc dynamic fileprivate func vNotes_viewForRange_firstRect_actualRange(
        _ range: NSRange,
        firstRect: NSRectPointer?,
        actualRange: NSRangePointer?
    ) -> NSView? {
        nil
    }
}
