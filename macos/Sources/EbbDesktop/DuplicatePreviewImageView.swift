import AppKit

final class DuplicatePreviewImageView: NSImageView {
    private var dragLocation: NSPoint?
    private var viewport: DuplicatePreviewScrollView? { enclosingScrollView as? DuplicatePreviewScrollView }

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let viewport else { return }
        window?.makeFirstResponder(self)
        if event.clickCount == 2 {
            viewport.toggleInspection(at: viewport.contentView.convert(event.locationInWindow, from: nil))
            dragLocation = nil
        } else { dragLocation = event.locationInWindow }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let previous = dragLocation, let viewport else { return }
        let location = event.locationInWindow
        viewport.pan(by: NSSize(width: (previous.x - location.x) / viewport.magnification,
                                height: (previous.y - location.y) / viewport.magnification))
        dragLocation = location
    }

    override func mouseUp(with event: NSEvent) { dragLocation = nil }

    override func keyDown(with event: NSEvent) {
        if let viewport { viewport.keyDown(with: event) }
        else { super.keyDown(with: event) }
    }

    override func resetCursorRects() {
        addCursorRect(visibleRect, cursor: viewport?.isFitted == false ? .openHand : .arrow)
    }
}
