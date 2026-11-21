import AppKit

final class SearchFieldEditor: NSSearchField {
    override class var cellClass: AnyClass? {
        get { SearchFieldCell.self }
        set {}
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { superview?.needsDisplay = true }
        return accepted
    }

    override func textDidEndEditing(_ notification: Notification) {
        super.textDidEndEditing(notification)
        superview?.needsDisplay = true
    }
}

private final class SearchFieldCell: NSSearchFieldCell {
    override func searchTextRect(forBounds rect: NSRect) -> NSRect {
        let base = super.searchTextRect(forBounds: rect)
        let lineHeight = font.map { ceil($0.ascender - $0.descender + $0.leading) } ?? base.height
        let offset = max(0, floor((rect.height - lineHeight) / 2))
        return NSRect(x: base.origin.x, y: rect.origin.y + offset, width: base.width, height: min(base.height, lineHeight))
    }
}
