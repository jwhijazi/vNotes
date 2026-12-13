import AppKit
import SwiftUI

/// The rendered Markdown preview.
///
/// An `NSTextView` keeps links selectable and clickable, and lets the preview
/// find the link under the pointer for the hover card. The text is read-only.
struct MarkdownPreviewTextView: NSViewRepresentable {
    let source: String
    let baseFont: NSFont
    let linkColor: NSColor
    let maxContentWidth: CGFloat?
    let styleKey: String
    let controller: EditorController
    /// The note's folder, used to resolve relative image links.
    var assetBaseURL: URL?
    var imageMaxWidth: CGFloat = 640
    /// Called when the person clicks a remote picture placeholder.
    var onSaveRemoteImage: ((URL, String) -> Void)?
    /// Called when the person clicks a missing picture to choose it again.
    var onLocateImage: ((String, String) -> Void)?
    /// The note preview offers the reading bar and Assistant selection actions.
    /// The Assistant's own answer preview is a plain reading surface.
    var offersAssistantActions = false
    /// Follow the newest text when the reader is already at the bottom. The
    /// Assistant panel uses this while an answer streams.
    var sticksToBottom = false

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false

        let textView = LinkPreviewTextView(frame: .zero)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                                  height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(width: 0,
                                                       height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainerInset = NSSize(width: 20, height: 20)
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = true
        textView.drawsBackground = true
        textView.backgroundColor = .textBackgroundColor
        textView.displaysLinkToolTips = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.usesFindBar = false
        textView.setAccessibilityLabel("Markdown preview")
        textView.setAccessibilityHelp("Rendered Markdown. Links open in your browser.")
        textView.delegate = context.coordinator
        scrollView.documentView = textView
        textView.frame = NSRect(origin: .zero, size: scrollView.contentSize)

        let coordinator = context.coordinator
        coordinator.textView = textView
        coordinator.scrollView = scrollView
        coordinator.maxContentWidth = maxContentWidth
        coordinator.controller = controller
        coordinator.sticksToBottom = sticksToBottom
        coordinator.onSaveRemoteImage = onSaveRemoteImage
        coordinator.onLocateImage = onLocateImage
        textView.onHover = { [weak coordinator] point in
            coordinator?.hover(at: point)
        }
        textView.onExit = { [weak coordinator] in
            coordinator?.mouseExited()
        }
        if offersAssistantActions {
            textView.onAssistantAction = { [weak coordinator, weak textView] action in
                guard let textView else { return }
                coordinator?.controller?.updatePreviewSelection(from: textView)
                coordinator?.controller?.beginAssistantSelection(action)
            }
        }
        coordinator.observeScroll()
        coordinator.update(source: source,
                           baseFont: baseFont,
                           linkColor: linkColor,
                           styleKey: styleKey,
                           assetBaseURL: assetBaseURL,
                           imageMaxWidth: imageMaxWidth,
                           force: true)
        controller.attachPreview(textView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? LinkPreviewTextView else { return }
        context.coordinator.textView = textView
        context.coordinator.scrollView = scrollView
        context.coordinator.maxContentWidth = maxContentWidth
        context.coordinator.controller = controller
        context.coordinator.sticksToBottom = sticksToBottom
        context.coordinator.onSaveRemoteImage = onSaveRemoteImage
        context.coordinator.onLocateImage = onLocateImage
        if offersAssistantActions {
            textView.onAssistantAction = { [weak coordinator = context.coordinator,
                                             weak textView] action in
                guard let textView else { return }
                coordinator?.controller?.updatePreviewSelection(from: textView)
                coordinator?.controller?.beginAssistantSelection(action)
            }
        }
        context.coordinator.update(source: source,
                                   baseFont: baseFont,
                                   linkColor: linkColor,
                                   styleKey: styleKey,
                                   assetBaseURL: assetBaseURL,
                                   imageMaxWidth: imageMaxWidth)
        context.coordinator.applyReadingWidth()
        controller.attachPreview(textView)
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        if let textView = coordinator.textView {
            coordinator.controller?.detachPreview(textView)
        }
        coordinator.tearDown()
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate, NSPopoverDelegate {
        private struct Key: Equatable {
            let source: String
            let fontName: String
            let fontSize: CGFloat
            let styleKey: String
            let assetBasePath: String
        }

        weak var textView: LinkPreviewTextView?
        weak var scrollView: NSScrollView?
        weak var controller: EditorController?
        var maxContentWidth: CGFloat?
        var sticksToBottom = false
        var onSaveRemoteImage: ((URL, String) -> Void)?
        var onLocateImage: ((String, String) -> Void)?

        private var lastKey: Key?
        private var hoverTimer: Timer?
        private var popoverCloseTimer: Timer?
        private var pendingURL: URL?
        private var pendingRange: NSRange?
        private var popover: NSPopover?
        private var popoverURL: URL?
        private var popoverRange: NSRange?

        /// First preview opens after a short hover. Replacing a shown preview
        /// waits a little longer, so the pointer can cross neighboring links
        /// on its way to the card without the card flickering.
        private static let previewDelay: TimeInterval = 0.35
        private static let previewSwapDelay: TimeInterval = 0.55

        func update(source: String,
                    baseFont: NSFont,
                    linkColor: NSColor,
                    styleKey: String,
                    assetBaseURL: URL?,
                    imageMaxWidth: CGFloat,
                    force: Bool = false) {
            let key = Key(source: source,
                          fontName: baseFont.fontName,
                          fontSize: baseFont.pointSize,
                          styleKey: styleKey,
                          assetBasePath: assetBaseURL?.path ?? "")
            guard force || key != lastKey else { return }
            lastKey = key
            guard let textView else { return }

            dismissPreview()
            let origin = scrollView?.contentView.bounds.origin ?? .zero
            let oldMaxY = scrollView.map {
                max(0, textView.frame.height - $0.contentView.bounds.height)
            } ?? 0
            let wasAtBottom = origin.y >= oldMaxY - 24

            let content = MarkdownPreviewContent.make(source: source,
                                                      baseFont: baseFont,
                                                      linkColor: linkColor,
                                                      assetBaseURL: assetBaseURL,
                                                      maxImageWidth: imageMaxWidth)

            textView.defaultParagraphStyle = content.paragraphStyle
            textView.textStorage?.setAttributedString(content.attributedString)
            textView.codeBlockRanges = content.codeBlockRanges
            if let offset = textView.readPositionOffset {
                textView.readPositionOffset = min(offset, (textView.string as NSString).length)
            }
            textView.linkTextAttributes = [
                .foregroundColor: linkColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .cursor: NSCursor.pointingHand
            ]
            controller?.updatePreviewSelection(from: textView)

            if let scrollView {
                scrollView.layoutSubtreeIfNeeded()
                let maxY = max(0, textView.frame.height - scrollView.contentView.bounds.height)
                let y = (sticksToBottom && wasAtBottom) ? maxY : min(max(0, origin.y), maxY)
                scrollView.contentView.scroll(to: NSPoint(x: 0, y: y))
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
        }

        // MARK: - Reading width

        func applyReadingWidth() {
            guard let textView, let scrollView else { return }
            let available = scrollView.contentSize.width
            guard available > 0 else { return }

            let inset: CGFloat
            if let maxContentWidth, available > maxContentWidth + 40 {
                inset = (available - maxContentWidth) / 2
            } else {
                inset = 20
            }
            guard abs(textView.textContainerInset.width - inset) > 0.5 else { return }
            textView.textContainerInset = NSSize(width: inset, height: 20)
        }

        // MARK: - Hover

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? LinkPreviewTextView else { return }
            controller?.updatePreviewSelection(from: textView)
        }

        func hover(at point: NSPoint) {
            popoverCloseTimer?.invalidate()
            popoverCloseTimer = nil

            guard let textView,
                  let storage = textView.textStorage,
                  storage.length > 0 else { return }

            let rawIndex = textView.characterIndexForInsertion(at: point)
            let index = min(max(0, rawIndex), storage.length - 1)
            var range = NSRange()
            let link = storage.attribute(.link, at: index, effectiveRange: &range) as? URL

            guard let link, isWebLink(link) else {
                if popover?.isShown == true {
                    cancelPending()
                    if isPointNearPopoverLink(point, in: textView) { return }
                    schedulePopoverCloseCheck()
                } else {
                    dismissPreview()
                }
                return
            }

            if link == popoverURL, popover?.isShown == true {
                cancelPending()
                return
            }
            if link == pendingURL, hoverTimer != nil { return }

            // Keep a shown card while the pointer moves over a different link.
            // The card is replaced only after the new link has been hovered for
            // `previewSwapDelay`, so crossing a stack of links to reach the card
            // does not close it. Nothing is shown during the first hover, so
            // that path keeps the short delay.
            let isReplacing = popover?.isShown == true
            if !isReplacing {
                closePopover()
            }
            cancelPending()
            pendingURL = link
            pendingRange = range

            let delay = isReplacing ? Self.previewSwapDelay : Self.previewDelay
            let timer = Timer(timeInterval: delay,
                              target: self,
                              selector: #selector(showPendingPreview(_:)),
                              userInfo: nil,
                              repeats: false)
            RunLoop.main.add(timer, forMode: .common)
            hoverTimer = timer
        }

        @objc private func showPendingPreview(_ timer: Timer) {
            hoverTimer = nil
            guard let url = pendingURL,
                  let range = pendingRange,
                  let textView,
                  let storage = textView.textStorage,
                  range.location < storage.length,
                  let current = storage.attribute(.link, at: range.location, effectiveRange: nil) as? URL,
                  current == url else { return }

            pendingURL = nil
            pendingRange = nil
            showPopover(url: url, range: range, in: textView)
        }

        func mouseExited() {
            cancelPending()
            if popover?.isShown == true {
                schedulePopoverCloseCheck()
                return
            }
            dismissPreview()
        }

        private func schedulePopoverCloseCheck() {
            popoverCloseTimer?.invalidate()
            let timer = Timer(timeInterval: 1.0,
                              target: self,
                              selector: #selector(checkPopoverClose(_:)),
                              userInfo: nil,
                              repeats: false)
            RunLoop.main.add(timer, forMode: .common)
            popoverCloseTimer = timer
        }

        @objc private func checkPopoverClose(_ timer: Timer) {
            popoverCloseTimer = nil
            guard let popover, popover.isShown else { return }

            if let window = popover.contentViewController?.view.window,
               window.frame.contains(NSEvent.mouseLocation) {
                return
            }

            guard let textView,
                  let storage = textView.textStorage,
                  storage.length > 0,
                  let window = textView.window else {
                dismissPreview()
                return
            }
            let windowPoint = window.convertPoint(fromScreen: NSEvent.mouseLocation)
            let viewPoint = textView.convert(windowPoint, from: nil)
            if isPointNearPopoverLink(viewPoint, in: textView) { return }

            let index = min(max(0, textView.characterIndexForInsertion(at: viewPoint)),
                            storage.length - 1)
            let link = storage.attribute(.link, at: index, effectiveRange: nil) as? URL
            if link == popoverURL { return }
            if hoverTimer != nil { return }

            dismissPreview()
        }

        /// A small cushion around the current link so tiny pointer moves do not
        /// start the dismissal timer at all.
        private func isPointNearPopoverLink(_ point: NSPoint, in textView: NSTextView) -> Bool {
            guard let range = popoverRange,
                  range.length > 0,
                  let window = textView.window else { return false }

            let first = textView.firstRect(forCharacterRange: NSRange(location: range.location, length: 1),
                                           actualRange: nil)
            let lastIndex = max(range.location, NSMaxRange(range) - 1)
            let last = textView.firstRect(forCharacterRange: NSRange(location: lastIndex, length: 1),
                                          actualRange: nil)
            var rect = textView.convert(window.convertFromScreen(first.union(last)), from: nil)
            guard !rect.isEmpty else { return false }
            rect = rect.insetBy(dx: -12, dy: -12)
            return rect.contains(point)
        }

        private func showPopover(url: URL, range: NSRange, in textView: LinkPreviewTextView) {
            closePopover()
            let card = LinkPreviewCard(url: url) { [weak self] size in
                self?.resizePopover(to: size)
            }
            let host = NSHostingController(rootView: card)
            let popover = NSPopover()
            popover.behavior = .transient
            popover.animates = true
            popover.delegate = self
            popover.contentViewController = host
            // A small initial height matches the loading card. Showing the
            // old 240 pt default made the card appear far from the link and
            // jump when SwiftUI reported its real size.
            popover.contentSize = NSSize(width: 360, height: 120)
            popoverURL = url
            popoverRange = range
            popover.show(relativeTo: anchorRect(for: range, in: textView),
                         of: textView,
                         preferredEdge: .maxY)
            self.popover = popover
            pinPopoverToLink()
        }

        private func resizePopover(to size: CGSize) {
            guard let popover, popover.isShown,
                  textView != nil,
                  popoverRange != nil else { return }
            let width = max(320, size.width)
            let height = max(80, size.height)
            guard abs(popover.contentSize.width - width) > 1
                    || abs(popover.contentSize.height - height) > 1 else { return }
            popover.contentSize = NSSize(width: width, height: height)
            DispatchQueue.main.async { [weak self] in
                self?.pinPopoverToLink()
            }
        }

        /// A shown popover keeps its top edge fixed when its height changes.
        /// When it sits above the link, that top edge is the far edge, so the
        /// card drifts up and away from the link. Pin the anchored edge back
        /// against the link after a size or layout change.
        private func pinPopoverToLink() {
            guard let popover, popover.isShown,
                  let textView,
                  let range = popoverRange,
                  let window = popover.contentViewController?.view.window,
                  let textViewWindow = textView.window else { return }
            let anchor = anchorRect(for: range, in: textView)
            let anchorScreen = textViewWindow.convertToScreen(
                textView.convert(anchor, to: nil)
            )
            var frame = window.frame
            if frame.minY >= anchorScreen.midY {
                // The card is above the link; pin its bottom edge.
                frame.origin.y = anchorScreen.maxY
            } else {
                // The card is below the link; pin its top edge.
                frame.origin.y = anchorScreen.minY - frame.height
            }
            window.setFrame(frame, display: true)
        }

        private func anchorRect(for range: NSRange, in textView: NSTextView) -> NSRect {
            let screenRect = textView.firstRect(forCharacterRange: range, actualRange: nil)
            guard let window = textView.window else {
                return NSRect(x: 0, y: 0, width: 1, height: 1)
            }
            var local = textView.convert(window.convertFromScreen(screenRect), from: nil)
            if local.isEmpty {
                local = NSRect(x: 0, y: textView.bounds.midY, width: 1, height: 1)
            }
            return local
        }

        private func closePopover() {
            popoverCloseTimer?.invalidate()
            popoverCloseTimer = nil
            if let closing = popover {
                // Keep the hosting controller alive through the close
                // animation. Releasing it inside the close can leave AppKit
                // with a dangling view during a pending layout pass.
                popover = nil
                closing.performClose(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    _ = closing
                }
            }
            popoverURL = nil
            popoverRange = nil
        }

        private func cancelPending() {
            hoverTimer?.invalidate()
            hoverTimer = nil
            pendingURL = nil
            pendingRange = nil
        }

        private func dismissPreview() {
            cancelPending()
            closePopover()
        }

        private func isWebLink(_ url: URL) -> Bool {
            guard let scheme = url.scheme?.lowercased() else { return false }
            return scheme == "http" || scheme == "https"
        }

        func popoverDidShow(_ notification: Notification) {
            guard (notification.object as? NSPopover) === popover else { return }
            pinPopoverToLink()
            // The hosting controller can apply its measured size one run loop
            // after the show animation starts.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.pinPopoverToLink()
            }
        }

        func popoverDidClose(_ notification: Notification) {
            guard (notification.object as? NSPopover) === popover else { return }
            popoverCloseTimer?.invalidate()
            popoverCloseTimer = nil
            popover = nil
            popoverURL = nil
            popoverRange = nil
        }

        // MARK: - Link clicks

        func textView(_ textView: NSTextView,
                      clickedOnLink link: Any,
                      at charIndex: Int) -> Bool {
            if let saveURL = link as? URL,
               saveURL.scheme == MarkdownImage.saveScheme {
                if let request = MarkdownImage.saveRequest(from: saveURL) {
                    onSaveRemoteImage?(request.url, request.alt)
                }
                return true
            }
            if let locateURL = link as? URL,
               locateURL.scheme == MarkdownImage.locateScheme {
                if let request = MarkdownImage.locateRequest(from: locateURL) {
                    onLocateImage?(request.path, request.alt)
                }
                return true
            }

            let url: URL?
            if let value = link as? URL {
                url = value
            } else if let string = link as? String {
                url = URL(string: string)
            } else {
                url = nil
            }
            guard let url, let scheme = url.scheme?.lowercased(),
                  ["http", "https", "mailto"].contains(scheme) else { return false }
            NSWorkspace.shared.open(url)
            dismissPreview()
            return true
        }

        // MARK: - Scroll and teardown

        func observeScroll() {
            guard let scrollView else { return }
            scrollView.postsFrameChangedNotifications = true
            scrollView.contentView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(self,
                                                   selector: #selector(scrollBoundsDidChange(_:)),
                                                   name: NSView.boundsDidChangeNotification,
                                                   object: scrollView.contentView)
            NotificationCenter.default.addObserver(self,
                                                   selector: #selector(scrollFrameDidChange(_:)),
                                                   name: NSView.frameDidChangeNotification,
                                                   object: scrollView)
        }

        @objc private func scrollBoundsDidChange(_ notification: Notification) {
            dismissPreview()
        }

        @objc private func scrollFrameDidChange(_ notification: Notification) {
            applyReadingWidth()
        }

        func tearDown() {
            NotificationCenter.default.removeObserver(self)
            dismissPreview()
        }
    }
}

/// An `NSTextView` that reports pointer movement so links can show a hover card.
///
/// It adopts `NSViewToolTipOwner` so its tooltip callback is exposed to
/// Objective-C. Without the conformance, AppKit cannot call
/// `view(_:stringForToolTip:point:userData:)` and shows the view's debug
/// description instead.
final class LinkPreviewTextView: NSTextView, NSViewToolTipOwner {
    var onHover: ((NSPoint) -> Void)?
    var onExit: (() -> Void)?
    /// Runs an Assistant selection action from the preview's context menu.
    var onAssistantAction: (@MainActor (AssistantSelectionAction) -> Void)?

    /// Character ranges of the fenced blocks the preview drew as panels.
    var codeBlockRanges: [NSRange] = [] {
        didSet {
            guard oldValue != codeBlockRanges else { return }
            needsDisplay = true
        }
    }

    /// Where the person clicked to start reading aloud, as an offset into the
    /// rendered text. Nil until the first click or key move, so speech starts
    /// at the top of the note by default. A 2 pt accent bar marks it: a real
    /// insertion point would claim the read-only preview is editable.
    var readPositionOffset: Int? {
        didSet {
            guard oldValue != readPositionOffset else { return }
            needsDisplay = true
        }
    }

    private var linkTrackingArea: NSTrackingArea?
    private let imageMenuItemKey = "vNotes.previewImageMenuItem"
    private let assistantMenuItemKey = "vNotes.previewAssistantMenuItem"
    private var clickedImagePath: String?
    private var imageToolTipTag: NSView.ToolTipTag?

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        CodeBlockPanel.draw(codeBlockRanges, in: self)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        drawReadPosition(in: dirtyRect)
    }

    override func mouseDown(with event: NSEvent) {
        // NSTextView tracks the whole click, drag, and release inside
        // `mouseDown`, so the selection is final when it returns. A `mouseUp`
        // override never sees an ordinary click.
        super.mouseDown(with: event)
        updateReadPosition()
    }

    override func keyDown(with event: NSEvent) {
        super.keyDown(with: event)
        updateReadPosition()
    }

    func updateReadPosition() {
        let range = selectedRange()
        let length = (string as NSString).length
        let offset = max(0, min(range.location, length))
        // A click on a link opens it, and an image placeholder runs its own
        // action. Neither should leave a reading bar behind.
        if offset < length,
           let storage = textStorage,
           storage.attribute(.link, at: offset, effectiveRange: nil) != nil {
            return
        }
        readPositionOffset = offset
    }

    /// Draws the reading bar at the start of the selected line. The bar sits
    /// at the character the person clicked, at the line's own height.
    private func drawReadPosition(in dirtyRect: NSRect) {
        guard let offset = readPositionOffset,
              let layoutManager,
              let textContainer,
              layoutManager.numberOfGlyphs > 0 else { return }
        let length = (string as NSString).length
        guard length > 0 else { return }

        let clamped = min(max(0, offset), length)
        let glyphIndex: Int
        let x: CGFloat
        if clamped >= length {
            glyphIndex = layoutManager.numberOfGlyphs - 1
            let last = layoutManager.boundingRect(
                forGlyphRange: NSRange(location: glyphIndex, length: 1),
                in: textContainer
            )
            x = last.maxX
        } else {
            glyphIndex = layoutManager.glyphIndexForCharacter(at: clamped)
            let glyph = layoutManager.boundingRect(
                forGlyphRange: NSRange(location: glyphIndex, length: 1),
                in: textContainer
            )
            x = glyph.minX
        }

        var line = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
        let origin = textContainerOrigin
        line.origin.x = origin.x + x
        line.origin.y += origin.y
        line.size.width = 2

        let bar = NSRect(x: line.minX,
                         y: line.minY + 1,
                         width: 2,
                         height: max(4, line.height - 2))
        guard bar.intersects(dirtyRect) else { return }

        Palette.accentNSColor.setFill()
        NSBezierPath(roundedRect: bar, xRadius: 1, yRadius: 1).fill()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.acceptsMouseMovedEvents = true
        refreshImageToolTips()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        refreshImageToolTips()
    }

    // MARK: - Assistant actions

    /// The Assistant submenu the preview's context menu adds for a selection.
    /// Improve Writing is editing-only, so it is not offered here.
    func assistantMenu() -> NSMenuItem? {
        guard onAssistantAction != nil, selectedRange().length > 0 else { return nil }

        let root = NSMenuItem(title: "Assistant", action: nil, keyEquivalent: "")
        root.representedObject = assistantMenuItemKey
        root.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil)

        let submenu = NSMenu()
        submenu.addItem(assistantItem("Ask Assistant", action: .ask))
        submenu.addItem(assistantItem("Explain", action: .explain))
        submenu.addItem(assistantItem("Summarize", action: .summarize))
        root.submenu = submenu
        return root
    }

    private func assistantItem(_ title: String, action: AssistantSelectionAction) -> NSMenuItem {
        let item = NSMenuItem(title: title,
                              action: #selector(runAssistantAction(_:)),
                              keyEquivalent: "")
        item.target = self
        item.representedObject = action.rawValue
        return item
    }

    @objc private func runAssistantAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let action = AssistantSelectionAction(rawValue: raw) else { return }
        onAssistantAction?(action)
    }

    // MARK: - Image actions

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        menu.items
            .filter { $0.representedObject as? String == imageMenuItemKey }
            .forEach { menu.removeItem($0) }
        menu.items
            .filter { $0.representedObject as? String == assistantMenuItemKey }
            .forEach { menu.removeItem($0) }

        if let assistant = assistantMenu() {
            if !menu.items.isEmpty {
                menu.addItem(.separator())
            }
            menu.addItem(assistant)
        }

        guard let path = imagePath(at: event) else { return menu }

        clickedImagePath = path
        if !menu.items.isEmpty {
            menu.addItem(.separator())
        }
        menu.addItem(imageMenuItem("Open Image", action: #selector(openImageFromMenu)))
        menu.addItem(imageMenuItem("Reveal in Finder", action: #selector(revealImageFromMenu)))
        menu.addItem(imageMenuItem("Copy Image", action: #selector(copyImageFromMenu)))
        return menu
    }

    private func imagePath(at event: NSEvent) -> String? {
        guard let storage = textStorage, storage.length > 0 else { return nil }
        let point = convert(event.locationInWindow, from: nil)
        let raw = characterIndexForInsertion(at: point)
        for index in [raw, raw - 1, raw + 1] where index >= 0 && index < storage.length {
            if let path = storage.attribute(.vNotesImagePath,
                                            at: index,
                                            effectiveRange: nil) as? String {
                return path
            }
        }
        return nil
    }

    private func imageMenuItem(_ title: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = imageMenuItemKey
        return item
    }

    @objc private func openImageFromMenu() {
        guard let clickedImagePath else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: clickedImagePath))
    }

    @objc private func revealImageFromMenu() {
        guard let clickedImagePath else { return }
        NSWorkspace.shared.activateFileViewerSelecting(
            [URL(fileURLWithPath: clickedImagePath)]
        )
    }

    @objc private func copyImageFromMenu() {
        guard let clickedImagePath,
              let image = NSImage(contentsOf: URL(fileURLWithPath: clickedImagePath)) else {
            return
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([image])
    }

    // MARK: - Tooltips

    private func refreshImageToolTips() {
        guard window != nil else { return }
        if let imageToolTipTag {
            removeToolTip(imageToolTipTag)
        }
        imageToolTipTag = addToolTip(bounds, owner: self, userData: nil)
    }

    func view(_ view: NSView,
              stringForToolTip tag: NSView.ToolTipTag,
              point: NSPoint,
              userData data: UnsafeMutableRawPointer?) -> String {
        guard let storage = textStorage, storage.length > 0 else { return "" }
        let index = min(max(0, characterIndexForInsertion(at: point)),
                        storage.length - 1)
        return toolTipText(at: index)
    }

    /// A hover hint only for the clickable remote picture placeholder.
    func toolTipText(at index: Int) -> String {
        guard let storage = textStorage,
              index >= 0,
              index < storage.length,
              let link = storage.attribute(.link, at: index, effectiveRange: nil) as? URL,
              link.scheme == MarkdownImage.saveScheme else {
            return ""
        }
        return "Click to save beside the note"
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let linkTrackingArea {
            removeTrackingArea(linkTrackingArea)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        linkTrackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        onHover?(convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onExit?()
    }
}
