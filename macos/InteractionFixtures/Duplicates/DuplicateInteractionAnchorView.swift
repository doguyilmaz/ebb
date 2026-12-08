import AppKit

final class DuplicateInteractionAnchorView: NSView {
    weak var fixture: DuplicateInteractionFixture?
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        fixture?.contentView = window?.contentView
    }
}
