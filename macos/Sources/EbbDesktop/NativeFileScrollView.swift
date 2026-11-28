import AppKit

final class NativeFileScrollView: NSScrollView {
    var didScroll: ((CGFloat) -> Void)?
    var fitsSingleTableColumn = false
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
        guard let documentView else { return }
        // Match the real clip width even when AppKit keeps the original column size.
        if fitsSingleTableColumn, let table = documentView as? NSTableView,
           let column = table.tableColumns.first, contentSize.width > 0 {
            let width = contentSize.width
            if table.frame.width != width { table.setFrameSize(CGSize(width: width, height: table.frame.height)) }
            if column.width != width { column.width = width }
        }
        guard restoration != nil, contentSize.height > 0 else { return }
        // Constrain against the post-reload document, with scroll callbacks
        // suppressed while AppKit is still laying out its new rows.
        documentView.layoutSubtreeIfNeeded()
        guard let saved = restoration else { return }
        restoration = nil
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
