import AppKit

final class CommandSearchPanel: NSPanel {
    static let contentSize = NSSize(width: 640, height: 556)
    override var canBecomeKey: Bool { true }

    func installContent(_ controller: NSViewController, size: NSSize) {
        contentViewController = controller
        // A fresh hosting controller can initially propose a zero-sized
        // content view. Establish its window and view bounds before display.
        setContentSize(size)
        controller.view.frame = NSRect(origin: .zero, size: size)
        controller.view.autoresizingMask = [.width, .height]
    }

    func focusSearch() {
        contentView?.layoutSubtreeIfNeeded()
        if let field = contentView?.paletteSearchField() {
            makeFirstResponder(field)
            if !field.stringValue.isEmpty { field.selectText(nil) }
        }
    }

    static func origin(size: NSSize, parent: NSRect, screen: NSRect) -> NSPoint {
        NSPoint(x: max(screen.minX, min(parent.midX - size.width / 2, screen.maxX - size.width)),
                y: max(screen.minY, min(parent.maxY - 80 - size.height, screen.maxY - size.height)))
    }
}
