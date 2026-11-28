import AppKit

final class NativeFileScrollView: NSScrollView {
    var didScroll: ((CGFloat) -> Void)?
    var fitsSingleTableColumn = false
    private var restoration: (position: CGFloat, row: Int?, bottomClearance: CGFloat)?

    var retainedPosition: CGFloat { restoration?.position ?? contentView.bounds.minY }

    func restore(to position: CGFloat, revealingRow row: Int? = nil, bottomClearance: CGFloat = 0) {
        restoration = (position, row, bottomClearance)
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
        if let index = saved.row, let table = documentView as? NSTableView, (0..<table.numberOfRows).contains(index) {
            let row = table.rect(ofRow: index)
            let visibleHeight = max(0, bounds.height - saved.bottomClearance)
            if row.minY < bounds.minY || row.height > visibleHeight { bounds.origin.y = row.minY }
            else if row.maxY > bounds.minY + visibleHeight {
                let required = row.maxY - visibleHeight
                bounds.origin.y = required
                if saved.bottomClearance > 0 {
                    // Keep the first Contents row fully readable in this settled viewport.
                    let top = table.row(at: NSPoint(x: table.bounds.midX, y: required))
                    if top >= 0, top < index, table.rect(ofRow: top).minY < required {
                        let aligned = table.rect(ofRow: top + 1).minY
                        bounds.origin.y = aligned
                        if contentView.constrainBoundsRect(bounds).minY < aligned { bounds.origin.y = required }
                    }
                }
            }
        }
        contentView.scroll(to: contentView.constrainBoundsRect(bounds).origin)
        reflectScrolledClipView(contentView)
    }

    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        if restoration == nil { didScroll?(clipView.bounds.minY) }
    }
}
