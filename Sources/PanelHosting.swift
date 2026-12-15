import Cocoa
import SwiftUI

// MARK: - Non-Activating Panel & Hosting Views

final class NonActivatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class MovableHostView<Content: View>: NSHostingView<Content> {
    override var mouseDownCanMoveWindow: Bool { true }
}

/// Hosting view for the floating pill: keeps native `.intrinsicContentSize` auto-sizing
/// while distinguishing <4pt clicks (expand detail card) from >=4pt drags (move pill).
final class PillHostView<Content: View>: NSHostingView<Content> {
    var onClick: (() -> Void)?
    var onDragEnd: ((NSPoint) -> Void)?
    var onHoverChanged: ((Bool) -> Void)?
    var onLayout: (() -> Void)?

    private var dragStartScreen: NSPoint?
    private var dragStartOrigin: NSPoint?
    private var didDrag = false
    private var trackingArea: NSTrackingArea?

    var isPointerDown: Bool { dragStartScreen != nil }

    override func layout() {
        super.layout()
        onLayout?()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let old = trackingArea { removeTrackingArea(old) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) { onHoverChanged?(true) }
    override func mouseExited(with event: NSEvent) { onHoverChanged?(false) }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        dragStartScreen = NSEvent.mouseLocation
        dragStartOrigin = window?.frame.origin
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStartScreen, let orig = dragStartOrigin, let win = window else { return }
        let cur = NSEvent.mouseLocation
        let dx = cur.x - start.x, dy = cur.y - start.y
        if !didDrag && hypot(dx, dy) < 4.0 { return }
        didDrag = true
        win.setFrameOrigin(NSPoint(x: orig.x + dx, y: orig.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        let wasDrag = didDrag
        let origin = window?.frame.origin
        dragStartScreen = nil
        dragStartOrigin = nil
        didDrag = false
        if wasDrag {
            if let origin = origin { onDragEnd?(origin) }
        } else {
            onClick?()
        }
    }
}
