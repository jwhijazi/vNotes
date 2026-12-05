import AppKit
import SwiftUI

/// A transparent grip over the inspector divider.
///
/// On macOS 26 the system `NSSplitDividerView` answers hit tests in roughly a
/// one-point strip, so the resize cursor flickers and dragging mostly fails.
/// This view sits on top of the divider, owns the resize cursor, and moves the
/// split view divider during a drag.
struct InspectorResizeHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> InspectorResizeInstallerView {
        InspectorResizeInstallerView()
    }

    func updateNSView(_ nsView: InspectorResizeInstallerView, context: Context) {}
}

final class InspectorResizeInstallerView: NSView {
    private weak var splitView: NSSplitView?
    private var grip: InspectorDividerGripView?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            uninstall()
        } else {
            install()
        }
    }

    private func install() {
        guard grip == nil, let splitView = enclosingSplitView() else { return }
        let host = splitView.superview ?? splitView
        let grip = InspectorDividerGripView(splitView: splitView, host: host)
        host.addSubview(grip)
        self.grip = grip
        self.splitView = splitView

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(repositionGrip),
            name: NSSplitView.didResizeSubviewsNotification,
            object: splitView
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(repositionGrip),
            name: NSView.frameDidChangeNotification,
            object: splitView
        )
        if let item = splitView.arrangedSubviews.last {
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(repositionGrip),
                name: NSView.frameDidChangeNotification,
                object: item
            )
        }
        grip.reposition()
    }

    private func uninstall() {
        NotificationCenter.default.removeObserver(self)
        grip?.removeFromSuperview()
        grip = nil
        splitView = nil
    }

    @objc private func repositionGrip() {
        grip?.reposition()
    }

    private func enclosingSplitView() -> NSSplitView? {
        var view: NSView? = superview
        while let current = view {
            if let splitView = current as? NSSplitView,
               splitView.arrangedSubviews.count >= 2 {
                return splitView
            }
            view = current.superview
        }
        return nil
    }
}

private final class InspectorDividerGripView: NSView {
    private weak var splitView: NSSplitView?
    private weak var hostView: NSView?
    private weak var inspectorItem: NSView?
    private let dividerIndex: Int

    init(splitView: NSSplitView, host: NSView) {
        self.splitView = splitView
        self.hostView = host
        self.inspectorItem = splitView.arrangedSubviews.last
        self.dividerIndex = max(0, splitView.arrangedSubviews.count - 2)
        super.init(frame: .zero)
        setAccessibilityRole(.splitter)
        setAccessibilityLabel("Resize inspector")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeLeftRight)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        // Claim the drag; `mouseDragged(with:)` moves the divider.
    }

    override func mouseDragged(with event: NSEvent) {
        guard let splitView else { return }
        let x = splitView.convert(event.locationInWindow, from: nil).x
        splitView.setPosition(x, ofDividerAt: dividerIndex)
        reposition()
    }

    func reposition() {
        guard let splitView, let hostView, let inspectorItem else { return }
        let thickness = splitView.dividerThickness
        let dividerX = inspectorItem.frame.minX - thickness
        let width = thickness + 6
        let frameInSplit = NSRect(x: dividerX - 3,
                                  y: 0,
                                  width: width,
                                  height: splitView.bounds.height)
        if hostView.subviews.last !== self {
            hostView.addSubview(self, positioned: .above, relativeTo: nil)
        }
        let newFrame = hostView.convert(frameInSplit, from: splitView)
        guard newFrame != frame else { return }
        frame = newFrame
        window?.invalidateCursorRects(for: self)
    }
}
