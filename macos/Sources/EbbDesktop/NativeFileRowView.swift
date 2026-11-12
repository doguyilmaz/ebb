import AppKit

final class NativeFileRowView: NSTableRowView {
    var hovered = false { didSet { needsDisplay = true } }
    override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }
    override func drawBackground(in dirtyRect: NSRect) {
        if hovered && !isSelected {
            NSColor.labelColor.withAlphaComponent(0.035).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 7, dy: 2), xRadius: 7, yRadius: 7).fill()
        }
    }
    override func drawSelection(in dirtyRect: NSRect) {
        NSColor.controlAccentColor.withAlphaComponent(isEmphasized ? 0.13 : 0.07).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 7, dy: 2), xRadius: 7, yRadius: 7).fill()
        NSColor.controlAccentColor.withAlphaComponent(isEmphasized ? 0.9 : 0.45).setFill()
        NSBezierPath(roundedRect: CGRect(x: 7, y: 12, width: 2.5, height: max(0, bounds.height - 24)), xRadius: 1.25, yRadius: 1.25).fill()
    }
}
