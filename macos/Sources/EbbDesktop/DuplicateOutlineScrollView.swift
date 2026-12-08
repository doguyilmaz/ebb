import AppKit

final class DuplicateOutlineScrollView: NSScrollView {
    var restorePosition: CGFloat?
    var revealRow: Int?
    var didScroll: ((CGFloat) -> Void)?
    var bottomFade: ScrollBottomFadeView?

    override func layout() {
        super.layout()
        // Fit the complete row, including metadata and its action controls, to the
        // current viewport after both expansion and narrowing.
        if let table = documentView as? NSOutlineView, let name = table.tableColumns.first, contentSize.width > 0 {
            if abs(table.frame.width - contentSize.width) > 0.5 {
                table.setFrameSize(.init(width: contentSize.width, height: table.frame.height))
            }
            // AppKit's current table style contributes row edge insets as well
            // as intercell spacing. Measure those instead of assuming that
            // column widths plus spacing describe the complete painted row.
            let trailingEdge = table.rect(ofColumn: table.numberOfColumns - 1).maxX
            let availableWidth = max(0, contentSize.width - contentInsets.left - contentInsets.right)
            let width = max(name.minWidth, name.width + availableWidth - trailingEdge)
            if abs(name.width - width) > 0.5 { name.width = width }
        }
        guard contentSize.height > 0, let table = documentView as? NSOutlineView else { return }
        if let position = restorePosition {
            restorePosition = nil
            let bounds = NSRect(origin: NSPoint(x: 0, y: position), size: contentView.bounds.size)
            contentView.scroll(to: contentView.constrainBoundsRect(bounds).origin)
            reflectScrolledClipView(contentView)
        }
        if let row = revealRow {
            revealRow = nil
            if row < table.numberOfRows { table.scrollRowToVisible(row) }
        }
        bottomFade?.update()
    }

    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        if restorePosition == nil { didScroll?(clipView.bounds.minY) }
    }
}
