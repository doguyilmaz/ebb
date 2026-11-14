import AppKit

final class NativeFileTableView: NSTableView {
    var contextMenuProvider: ((Int) -> NSMenu?)?
    var keyHandler: ((NSEvent) -> Bool)?
    private var tracking: NSTrackingArea?
    private var hoveredRow = -1

    override func updateTrackingAreas() {
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .inVisibleRect, .activeInKeyWindow], owner: self)
        addTrackingArea(area)
        tracking = area
        super.updateTrackingAreas()
    }
    override func mouseMoved(with event: NSEvent) { highlight(row(at: convert(event.locationInWindow, from: nil))) }
    override func mouseExited(with event: NSEvent) { highlight(-1) }
    private func highlight(_ row: Int) {
        guard hoveredRow != row else { return }
        if hoveredRow >= 0 { (rowView(atRow: hoveredRow, makeIfNecessary: false) as? NativeFileRowView)?.hovered = false }
        hoveredRow = row
        if row >= 0 { (rowView(atRow: row, makeIfNecessary: false) as? NativeFileRowView)?.hovered = true }
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        let row = row(at: convert(event.locationInWindow, from: nil))
        return row >= 0 ? contextMenuProvider?(row) : nil
    }
    override func keyDown(with event: NSEvent) {
        if keyHandler?(event) != true { super.keyDown(with: event) }
    }
}
