import AppKit

final class NativeFileCell: NSTableCellView {
    let check = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let symbol = NSImageView()
    let name = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        check.controlSize = .small
        name.font = .systemFont(ofSize: 13, weight: .medium)
        name.lineBreakMode = .byTruncatingMiddle
        name.textColor = .labelColor
        detail.font = .systemFont(ofSize: 11)
        detail.textColor = .secondaryLabelColor
        detail.lineBreakMode = .byTruncatingMiddle
        symbol.imageScaling = .scaleProportionallyDown
        for view in [check, symbol, name, detail] { addSubview(view) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        super.layout()
        check.frame = CGRect(x: 14, y: 14, width: 18, height: 18)
        symbol.frame = CGRect(x: 41, y: 12, width: 20, height: 20)
        name.frame = CGRect(x: 72, y: 23, width: max(0, bounds.width - 82), height: 17)
        detail.frame = CGRect(x: 72, y: 6, width: max(0, bounds.width - 82), height: 15)
    }
}
