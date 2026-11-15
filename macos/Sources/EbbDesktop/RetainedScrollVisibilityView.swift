import AppKit

final class RetainedScrollVisibilityView: NSView {
    var visible = true
    override func viewDidMoveToSuperview() { super.viewDidMoveToSuperview(); applyVisibility() }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); applyVisibility() }
    func applyVisibility() {
        guard let scroll = enclosingScrollView else { return }
        scroll.isHidden = !visible
        scroll.setAccessibilityHidden(!visible)
    }
}
