import AppKit
import EbbCore

final class HistoryChangeDeltaCell: NSTableCellView {
    let value = NSTextField(labelWithString: "")
    private var delta: Int64 = 0
    private var fraction = 0.0
    private var color: NSColor { delta > 0 ? EbbTheme.nativeOrange : EbbTheme.nativeTide }
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        value.font = .monospacedDigitSystemFont(ofSize: 14, weight: .medium); value.alignment = .right
        value.lineBreakMode = .byTruncatingTail; addSubview(value)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func configure(_ change: Change, maximum: Double) {
        delta = change.delta; fraction = Double(delta.magnitude) / max(1, maximum)
        value.stringValue = (delta > 0 ? "+" : "−") + DiskFormat.bytes(delta.magnitude)
        value.textColor = color; needsDisplay = true
    }
    override func layout() {
        super.layout()
        value.frame = CGRect(x: 8, y: 19, width: max(0, bounds.width - 24), height: 20)
    }
    override func draw(_ dirtyRect: NSRect) {
        let rect = CGRect(x: 8, y: 12, width: max(0, bounds.width - 24), height: 3)
        color.withAlphaComponent(0.1).setFill(); NSBezierPath(roundedRect: rect, xRadius: 1.5, yRadius: 1.5).fill()
        color.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: CGRect(x: rect.minX, y: rect.minY, width: rect.width * min(1, fraction), height: rect.height), xRadius: 1.5, yRadius: 1.5).fill()
    }
}
