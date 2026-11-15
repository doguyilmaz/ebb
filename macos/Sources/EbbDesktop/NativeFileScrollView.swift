import AppKit

final class NativeFileScrollView: NSScrollView {
    var didScroll: ((CGFloat) -> Void)?
    private var restoration: CGFloat?

    var retainedPosition: CGFloat { restoration ?? contentView.bounds.minY }

    func restore(to position: CGFloat) {
        restoration = position
        needsLayout = true
    }

    // Explicit navigation supersedes a passive reload's saved viewport.
    func cancelRestoration() { restoration = nil }

    override func layout() {
        super.layout()
        guard let position = restoration, contentSize.height > 0, documentView != nil else { return }
        restoration = nil
        // AppKit finishes resizing its document before the saved position is
        // applied. A reload's intermediate clip bounds must not overwrite it.
        let bounds = NSRect(origin: NSPoint(x: 0, y: position), size: contentView.bounds.size)
        contentView.scroll(to: contentView.constrainBoundsRect(bounds).origin)
        reflectScrolledClipView(contentView)
    }

    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        if restoration == nil { didScroll?(clipView.bounds.minY) }
    }
}
