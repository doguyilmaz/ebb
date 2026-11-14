import AppKit

final class HistoryChangesHeader: NSView {
    weak var table: NSTableView?
    private var titles: [NSTextField] = []
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        for title in ["Folder", "From", "To", "Change"] {
            let label = NSTextField(labelWithString: title)
            label.font = .systemFont(ofSize: 13, weight: .medium); label.textColor = .secondaryLabelColor
            label.alignment = title == "Folder" ? .left : .right
            label.lineBreakMode = .byTruncatingTail
            titles.append(label); addSubview(label)
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        super.layout()
        guard let table else { return }
        for (index, label) in titles.enumerated() where index < table.numberOfColumns {
            let rect = convert(table.rect(ofColumn: index), from: table)
            label.frame = CGRect(x: rect.minX + (index == 0 ? 48 : 8), y: 7, width: max(0, rect.width - (index == 0 ? 60 : 24)), height: 20)
        }
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.separatorColor.withAlphaComponent(0.3).setFill()
        CGRect(x: 20, y: 0, width: max(0, bounds.width - 40), height: 0.5).fill()
    }
}
