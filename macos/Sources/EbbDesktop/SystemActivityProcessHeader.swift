import AppKit

final class SystemActivityProcessHeader: NSView {
    weak var table: NSTableView?
    private var titles: [NSTextField] = []
    override init(frame: NSRect) {
        super.init(frame: frame)
        for title in ["Process", "PID", "CPU", "Memory"] {
            let label = NSTextField(labelWithString: title)
            label.font = .systemFont(ofSize: 12, weight: .medium); label.textColor = .secondaryLabelColor
            label.alignment = title == "Process" ? .left : .right
            titles.append(label); addSubview(label)
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        super.layout()
        guard let table else { return }
        for (index, label) in titles.enumerated() where index < table.numberOfColumns {
            let rect = convert(table.rect(ofColumn: index), from: table)
            label.frame = CGRect(x: rect.minX + (index == 0 ? 14 : 8), y: 7, width: max(0, rect.width - (index == 0 ? 28 : 22)), height: 20)
        }
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.separatorColor.withAlphaComponent(0.3).setFill()
        CGRect(x: 0, y: 0, width: bounds.width, height: 0.5).fill()
    }
}
