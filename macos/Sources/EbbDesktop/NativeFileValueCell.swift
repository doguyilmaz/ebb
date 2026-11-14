import AppKit

final class NativeFileValueCell: NSTableCellView {
    var share: Double? { didSet { needsLayout = true; needsDisplay = true } }
    let value = NSTextField(labelWithString: "")
    var leadingInset: CGFloat = 4 { didSet { needsLayout = true } }
    var trailingInset: CGFloat = 4 { didSet { needsLayout = true } }
    override init(frame: NSRect) {
        super.init(frame: frame)
        value.lineBreakMode = .byTruncatingTail
        addSubview(value)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let share else { return }
        let track = CGRect(x: 4, y: 8, width: max(0, bounds.width - 8), height: 3)
        EbbTheme.nativePalette[0].withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: track, xRadius: 1.5, yRadius: 1.5).fill()
        EbbTheme.nativePalette[0].withAlphaComponent(0.8).setFill()
        NSBezierPath(roundedRect: CGRect(x: track.minX, y: track.minY, width: track.width * min(1, max(0, share)), height: track.height), xRadius: 1.5, yRadius: 1.5).fill()
    }
    override func layout() {
        super.layout()
        value.frame = CGRect(x: leadingInset, y: floor((bounds.height - 20) / 2), width: max(0, bounds.width - leadingInset - trailingInset), height: 20)
    }
}
