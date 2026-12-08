import AppKit

final class NativeFileScrollView: NSScrollView {
    private enum RowPlacement {
        case reveal(bottomClearance: CGFloat)
        case keepOffset(CGFloat)
    }

    var didScroll: ((CGFloat) -> Void)?
    var fitsSingleTableColumn = false
    private var restoration: (position: CGFloat, row: (index: Int, placement: RowPlacement)?)?

    var retainedPosition: CGFloat { restoration?.position ?? contentView.bounds.minY }

    func restore(to position: CGFloat, revealingRow row: Int? = nil, bottomClearance: CGFloat = 0) {
        restoration = (position, row.map { ($0, .reveal(bottomClearance: bottomClearance)) })
        needsLayout = true
    }

    func preserveTopTableRow() {
        guard restoration == nil, let table = documentView as? NSTableView else { return }
        let position = documentVisibleRect.minY
        guard position > 0 else { return }
        var point = NSPoint(x: table.bounds.midX, y: position)
        var row = table.row(at: point)
        if row < 0 {
            point.y += table.intercellSpacing.height
            row = table.row(at: point)
        }
        guard row >= 0 else { return }
        restoration = (position, (row, .keepOffset(position - table.rect(ofRow: row).minY)))
        needsLayout = true
    }

    // Explicit navigation supersedes a passive reload's saved viewport.
    func cancelRestoration() { restoration = nil }

    override func scrollWheel(with event: NSEvent) {
        if event.momentumPhase.isEmpty, event.scrollingDeltaY != 0 {
            cancelRestoration()
        }
        super.scrollWheel(with: event)
    }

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
        guard let pending = restoration, contentSize.height > 0 else { return }
        if pending.position == 0, pending.row == nil, documentView is NSTableView, documentView.isFlipped,
           contentView.bounds.minY == 0 {
            let top = NSRect(origin: .zero, size: contentView.bounds.size)
            if contentView.constrainBoundsRect(top).origin == contentView.bounds.origin {
                restoration = nil
                reflectScrolledClipView(contentView)
                return
            }
        }
        // Constrain against the post-reload document, with scroll callbacks
        // suppressed while AppKit is still laying out its new rows.
        documentView.layoutSubtreeIfNeeded()
        guard let saved = restoration else { return }
        restoration = nil
        var bounds = contentView.constrainBoundsRect(NSRect(origin: NSPoint(x: 0, y: saved.position), size: contentView.bounds.size))
        if let target = saved.row, let table = documentView as? NSTableView,
           (0..<table.numberOfRows).contains(target.index) {
            let row = table.rect(ofRow: target.index)
            switch target.placement {
            case let .keepOffset(offset):
                bounds.origin.y = row.minY + min(offset, max(0, row.height - 1))
            case let .reveal(bottomClearance):
                let visibleHeight = max(0, bounds.height - bottomClearance)
                if row.minY < bounds.minY || row.height > visibleHeight { bounds.origin.y = row.minY }
                else if row.maxY > bounds.minY + visibleHeight {
                    let required = row.maxY - visibleHeight
                    bounds.origin.y = required
                    if bottomClearance > 0 {
                        // Keep the first Contents row fully readable in this settled viewport.
                        let top = table.row(at: NSPoint(x: table.bounds.midX, y: required))
                        if top >= 0, top < target.index, table.rect(ofRow: top).minY < required {
                            let aligned = table.rect(ofRow: top + 1).minY
                            bounds.origin.y = aligned
                            if contentView.constrainBoundsRect(bounds).minY < aligned { bounds.origin.y = required }
                        }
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
