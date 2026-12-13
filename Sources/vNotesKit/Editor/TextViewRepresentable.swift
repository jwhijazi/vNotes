import AppKit
import SwiftUI

/// Wraps a real `NSTextView` so vNotes gets native undo, spellcheck,
/// selection and find/replace behaviour.
public struct TextViewRepresentable: NSViewRepresentable {
    @Binding public var text: String
    public let documentID: UUID
    public let font: NSFont
    public let controller: EditorController
    public let isEditable: Bool
    public let initialScrollOffset: CGFloat
    public let maxContentWidth: CGFloat?
    public let stylesMarkdown: Bool
    public let onScroll: (CGFloat) -> Void
    public let insertImages: ([NoteImageInput], Int?) -> Bool
    public let onChange: () -> Void

    public init(text: Binding<String>,
                documentID: UUID,
                font: NSFont,
                controller: EditorController,
                isEditable: Bool = true,
                initialScrollOffset: CGFloat = 0,
                maxContentWidth: CGFloat? = nil,
                stylesMarkdown: Bool = true,
                onScroll: @escaping (CGFloat) -> Void = { _ in },
                insertImages: @escaping ([NoteImageInput], Int?) -> Bool = { _, _ in false },
                onChange: @escaping () -> Void = {}) {
        self._text = text
        self.documentID = documentID
        self.font = font
        self.controller = controller
        self.isEditable = isEditable
        self.initialScrollOffset = initialScrollOffset
        self.maxContentWidth = maxContentWidth
        self.stylesMarkdown = stylesMarkdown
        self.onScroll = onScroll
        self.insertImages = insertImages
        self.onChange = onChange
    }

    public func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.backgroundColor = .textBackgroundColor

        // Same setup as `NSTextView.scrollableTextView()`, with the subclass
        // that draws the fenced-code panels behind the text.
        let textView = NoteTextView(frame: .zero)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                                  height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(width: 0,
                                                       height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        scrollView.documentView = textView

        textView.delegate = context.coordinator
        textView.onTableAction = { [weak coordinator = context.coordinator] action, index in
            coordinator?.handleTableAction(action, at: index)
        }
        textView.onAssistantAction = { [weak coordinator = context.coordinator] action in
            coordinator?.handleAssistantAction(action)
        }
        textView.onToggleHighlight = { [weak coordinator = context.coordinator] in
            coordinator?.parent.controller.toggleHighlight()
        }
        textView.onInsertImages = { [weak coordinator = context.coordinator] inputs, index in
            coordinator?.parent.insertImages(inputs, index) ?? false
        }
        textView.registerForDraggedTypes([.fileURL, .png, .tiff])
        textView.identifier = NSUserInterfaceItemIdentifier(documentID.uuidString)
        textView.isRichText = false
        textView.importsGraphics = false
        textView.isEditable = isEditable
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.usesFindBar = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isContinuousSpellCheckingEnabled = true
        // Spell checking and automatic correction stay on: the red underlines
        // and the corrections are what people expect from a text editor.
        // `SpellCorrectionPopoverGuard` stops the one AppKit popover that
        // crashes on macOS 27 from appearing.
        textView.isAutomaticSpellingCorrectionEnabled = true
        textView.inlinePredictionType = .no
        textView.mathExpressionCompletionType = .no
        SpellCorrectionPopoverGuard.install()
        textView.textContainerInset = NSSize(width: 20, height: 20)
        textView.backgroundColor = .textBackgroundColor
        textView.drawsBackground = true
        textView.textContainer?.lineFragmentPadding = 0
        textView.setContentHuggingPriority(.defaultLow, for: .vertical)
        textView.font = font
        textView.textColor = .labelColor
        Self.applyAccent(to: textView)
        textView.setAccessibilityLabel("Note content")
        textView.setAccessibilityHelp("Edit this note. Command-F opens find and replace.")
        textView.string = text
        Self.applyBodyStyle(to: textView, font: font)
        context.coordinator.styleMarkdown(in: textView, force: true)

        scrollView.postsFrameChangedNotifications = true
        context.coordinator.configure(textView: textView,
                                      scrollView: scrollView,
                                      maxContentWidth: maxContentWidth)

        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.scrollViewFrameDidChange(_:)),
            name: NSView.frameDidChangeNotification,
            object: scrollView
        )

        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.clipViewBoundsDidChange(_:)),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )

        if initialScrollOffset > 0 {
            DispatchQueue.main.async {
                guard let clipView = scrollView.contentView as NSClipView? else { return }
                scrollView.layoutSubtreeIfNeeded()
                let contentHeight = scrollView.documentView?.frame.height ?? 0
                let maxY = max(0, contentHeight - clipView.bounds.height)
                let y = min(max(0, initialScrollOffset), maxY)
                clipView.scroll(to: NSPoint(x: clipView.bounds.origin.x, y: y))
                scrollView.reflectScrolledClipView(clipView)
            }
        }

        DispatchQueue.main.async {
            context.coordinator.applyReadingWidth()
        }

        controller.attach(textView)
        return scrollView
    }

    public static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        NotificationCenter.default.removeObserver(
            coordinator,
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
        NotificationCenter.default.removeObserver(
            coordinator,
            name: NSView.frameDidChangeNotification,
            object: scrollView
        )
    }

    public func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        context.coordinator.parent = self
        var needsRestyle = false
        let identifier = NSUserInterfaceItemIdentifier(documentID.uuidString)
        if textView.identifier != identifier { textView.identifier = identifier }
        if textView.font != font {
            textView.font = font
            needsRestyle = true
        }
        if textView.isEditable != isEditable { textView.isEditable = isEditable }
        if textView.string != text {
            let selection = textView.selectedRange()
            textView.string = text
            let clamped = NSRange(location: min(selection.location, textView.string.count), length: 0)
            textView.setSelectedRange(clamped)
            needsRestyle = true
        }
        if needsRestyle {
            Self.applyBodyStyle(to: textView, font: font)
        }
        context.coordinator.styleMarkdown(in: textView)
        Self.applyAccent(to: textView)
        context.coordinator.maxContentWidth = maxContentWidth
        context.coordinator.applyReadingWidth()
        controller.attach(textView)
    }

    /// The extra leading the editor gives every line. The preview gets its
    /// paragraph separation from the Markdown's own blank lines.
    private static func bodyParagraphStyle() -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        return style
    }

    @MainActor
    private static func applyAccent(to textView: NSTextView) {
        let isDark = textView.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        textView.insertionPointColor = AccentColor.text(for: Palette.accentNSColor, isDark: isDark)
    }

    private static func applyBodyStyle(to textView: NSTextView, font: NSFont) {
        let style = bodyParagraphStyle()
        textView.defaultParagraphStyle = style
        textView.typingAttributes = [
            .font: font,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: style
        ]

        let length = (textView.string as NSString).length
        guard length > 0 else { return }
        if let current = textView.textStorage?.attribute(.paragraphStyle, at: 0, effectiveRange: nil)
            as? NSParagraphStyle,
           current == style {
            return
        }
        textView.textStorage?.addAttribute(.paragraphStyle,
                                           value: style,
                                           range: NSRange(location: 0, length: length))
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    public func updateCoordinator(_ coordinator: Coordinator) {
        coordinator.parent = self
    }

    @MainActor
    public final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: TextViewRepresentable
        let styler = MarkdownStyler()
        weak var textView: NSTextView?
        weak var scrollView: NSScrollView?
        var maxContentWidth: CGFloat?

        init(_ parent: TextViewRepresentable) {
            self.parent = parent
        }

        func handleTableAction(_ action: NoteTableAction, at index: Int) {
            switch action {
            case .insert:
                parent.controller.beginTableInsertion(at: index)
            case .edit:
                parent.controller.beginTableEditing(at: index)
            }
        }

        func handleAssistantAction(_ action: AssistantSelectionAction) {
            parent.controller.beginAssistantSelection(action)
        }

        func styleMarkdown(in textView: NSTextView, force: Bool = false) {
            styler.style(textView,
                         baseFont: parent.font,
                         enabled: parent.stylesMarkdown,
                         force: force)
        }

        func configure(textView: NSTextView,
                       scrollView: NSScrollView,
                       maxContentWidth: CGFloat?) {
            self.textView = textView
            self.scrollView = scrollView
            self.maxContentWidth = maxContentWidth
            applyReadingWidth()
        }

        /// Centers the text container at the comfortable measure, or returns it
        /// to the standard 20 pt margins when the window is narrow or the person
        /// chose full width.
        func applyReadingWidth() {
            guard let textView, let scrollView else { return }
            let available = scrollView.contentSize.width
            guard available > 0 else { return }

            let horizontalInset: CGFloat
            if let maxContentWidth, available > maxContentWidth + 40 {
                horizontalInset = (available - maxContentWidth) / 2
            } else {
                horizontalInset = 20
            }

            guard abs(textView.textContainerInset.width - horizontalInset) > 0.5 else { return }
            textView.textContainerInset = NSSize(width: horizontalInset, height: 20)
            textView.needsDisplay = true
        }

        @objc func scrollViewFrameDidChange(_ notification: Notification) {
            MainActor.assumeIsolated {
                applyReadingWidth()
            }
        }

        public func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            let newValue = textView.string
            if parent.text != newValue {
                // Update the binding synchronously so `updateNSView` (which runs on
                // the next SwiftUI pass) sees the new text and does not clobber
                // the text view with stale content.
                parent.text = newValue
            } else {
                parent.onChange()
            }
            styleMarkdown(in: textView)
            parent.controller.updateSelection(from: textView)
            parent.controller.attach(textView)
        }

        public func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.controller.updateSelection(from: textView)
            parent.controller.attach(textView)
        }

        @objc public func clipViewBoundsDidChange(_ notification: Notification) {
            guard let clipView = notification.object as? NSClipView else { return }
            parent.onScroll(clipView.bounds.origin.y)
        }
    }
}
