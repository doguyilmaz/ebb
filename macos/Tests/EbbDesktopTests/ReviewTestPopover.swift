import AppKit

@MainActor
final class ReviewTestPopover: NSPopover {
    private var fixtureShown = false
    private var fixtureClosing = false
    private(set) var presentationCount = 0
    private(set) var positioning: (rect: NSRect, view: NSView)?
    override var isShown: Bool { fixtureShown }

    override func show(relativeTo positioningRect: NSRect, of positioningView: NSView, preferredEdge: NSRectEdge) {
        fixtureShown = true
        presentationCount += 1
        positioning = (positioningRect, positioningView)
    }

    override func performClose(_ sender: Any?) {
        guard fixtureShown, !fixtureClosing else { return }
        fixtureClosing = true
        delegate?.popoverWillClose?(Notification(name: NSPopover.willCloseNotification, object: self))
    }

    func finishClosing() {
        guard fixtureClosing else { return }
        fixtureClosing = false
        fixtureShown = false
        delegate?.popoverDidClose?(Notification(name: NSPopover.didCloseNotification, object: self))
    }
}
