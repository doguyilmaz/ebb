import AppKit

final class FindingLocationCell: NSTableCellView {
    let name = NSTextField(labelWithString: "")
    let location = NSTextField(labelWithString: "")
    override init(frame: NSRect) {
        super.init(frame: frame)
        name.font = .systemFont(ofSize: 14, weight: .medium)
        name.lineBreakMode = .byTruncatingMiddle
        location.font = .systemFont(ofSize: 13)
        location.textColor = .secondaryLabelColor
        location.lineBreakMode = .byTruncatingMiddle
        addSubview(name); addSubview(location)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        super.layout()
        name.frame = NSRect(x: 12, y: 28, width: max(0, bounds.width - 20), height: 20)
        location.frame = NSRect(x: 12, y: 7, width: max(0, bounds.width - 20), height: 18)
    }
}
