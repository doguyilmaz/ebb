import AppKit

final class OperationHistoryHeader: NSView {
    weak var table: NSTableView?
    private var titles: [NSTextField] = []
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        for title in ["Item", "Outcome", "Size", "When"] {
            let field = NSTextField(labelWithString: title)
            field.font = .systemFont(ofSize: 13, weight: .medium); field.textColor = .secondaryLabelColor
            field.alignment = title == "Size" || title == "When" ? .right : .left
            titles.append(field); addSubview(field)
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        super.layout()
        guard let table else { return }
        for (index, label) in titles.enumerated() where index < table.numberOfColumns {
            let rect = convert(table.rect(ofColumn: index), from: table)
            label.frame = CGRect(x: rect.minX+(index == 0 ? 48 : 8), y: 7, width: max(0, rect.width-(index == 0 ? 60 : 24)), height: 20)
        }
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.separatorColor.withAlphaComponent(0.3).setFill()
        CGRect(x: 18, y: 0, width: max(0, bounds.width-36), height: 0.5).fill()
    }
}
