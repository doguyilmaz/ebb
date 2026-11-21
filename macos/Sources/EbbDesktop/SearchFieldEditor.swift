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
    private func verticalSlice(of rect: NSRect) -> (CGFloat, CGFloat) {
        let lineHeight = font.map { ceil($0.ascender - $0.descender + $0.leading) } ?? rect.height
        let offset = max(0, floor((rect.height - lineHeight) / 2))
        return (offset, min(rect.height, lineHeight))
    }

    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        let base = super.drawingRect(forBounds: rect)
        let (offset, lineHeight) = verticalSlice(of: rect)
        return NSRect(x: base.origin.x, y: rect.origin.y + offset, width: base.width, height: min(base.height, lineHeight))
    }

    override func edit(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?) {
        let (offset, lineHeight) = verticalSlice(of: rect)
        super.edit(withFrame: NSRect(x: rect.origin.x, y: rect.origin.y + offset, width: rect.width, height: lineHeight), in: controlView, editor: textObj, delegate: delegate, event: event)
    }

    override func select(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, start selStart: Int, length selLength: Int) {
        let (offset, lineHeight) = verticalSlice(of: rect)
        super.select(withFrame: NSRect(x: rect.origin.x, y: rect.origin.y + offset, width: rect.width, height: lineHeight), in: controlView, editor: textObj, delegate: delegate, start: selStart, length: selLength)
    }
}
