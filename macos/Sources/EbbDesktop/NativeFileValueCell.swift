import AppKit

final class NativeFileValueCell: NSTableCellView {
    let value = NSTextField(labelWithString: "")
    override init(frame: NSRect) {
        super.init(frame: frame)
        value.lineBreakMode = .byTruncatingTail
        addSubview(value)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        super.layout()
        value.frame = CGRect(x: 4, y: floor((bounds.height - 17) / 2), width: max(0, bounds.width - 8), height: 17)
    }
}
