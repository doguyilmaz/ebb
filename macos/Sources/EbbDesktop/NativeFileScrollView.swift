import AppKit

final class NativeFileScrollView: NSScrollView {
    var didScroll: ((CGFloat) -> Void)?
    private var restoration: (position: CGFloat, revealedRow: NSRect?)?

    var retainedPosition: CGFloat { restoration?.position ?? contentView.bounds.minY }

    func restore(to position: CGFloat, revealing row: NSRect? = nil) {
        restoration = (position, row)
        needsLayout = true
    }

    // Explicit navigation supersedes a passive reload's saved viewport.
    func cancelRestoration() { restoration = nil }

    override func layout() {
        super.layout()
        guard let saved = restoration, contentSize.height > 0, documentView != nil else { return }
        restoration = nil
        // AppKit finishes resizing its document before the saved position is
        // applied. A reload's intermediate clip bounds must not overwrite it.
        var bounds = contentView.constrainBoundsRect(NSRect(origin: NSPoint(x: 0, y: saved.position), size: contentView.bounds.size))
        if let row = saved.revealedRow {
            if row.minY < bounds.minY { bounds.origin.y = row.minY }
            else if row.maxY > bounds.maxY { bounds.origin.y = row.maxY - bounds.height }
        }
        contentView.scroll(to: contentView.constrainBoundsRect(bounds).origin)
        reflectScrolledClipView(contentView)
    }

    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        if restoration == nil { didScroll?(clipView.bounds.minY) }
    }
}
