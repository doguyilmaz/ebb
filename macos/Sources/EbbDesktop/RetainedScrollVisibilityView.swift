import AppKit

final class RetainedScrollVisibilityView: NSView {
    var visible = true
    var topOnChangeOf: AnyHashable?
    private weak var scrollView: NSScrollView?
    private var presentedScope: AnyHashable?
    override func viewDidMoveToSuperview() { super.viewDidMoveToSuperview(); applyVisibility() }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); applyVisibility() }
    func applyVisibility() {
        guard let scroll = enclosingScrollView else { return }
        scroll.isHidden = !visible
        scroll.setAccessibilityHidden(!visible)
        guard visible else { return }

        let previous = scrollView === scroll ? presentedScope : nil
        scrollView = scroll
        presentedScope = topOnChangeOf
        guard let previous, let topOnChangeOf, previous != topOnChangeOf else { return }

        // Apply the new scope to the clip view during the view update. A lazy
        // scroll target can resolve later and overwrite newer user scrolling.
        let clip = scroll.contentView
        let document = clip.documentRect
        var bounds = clip.bounds
        bounds.origin.y = clip.isFlipped ? document.minY : document.maxY - bounds.height
        let origin = clip.constrainBoundsRect(bounds).origin
        if origin != clip.bounds.origin {
            clip.scroll(to: origin)
            scroll.reflectScrolledClipView(clip)
        }
    }
}
