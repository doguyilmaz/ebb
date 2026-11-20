import AppKit

final class CleanupNameCell: NSTableCellView {
    var key: String?
    let check = TideBezelButton(checkboxWithTitle: "", target: nil, action: nil)
    let symbol = NSImageView()
    let name = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        check.controlSize = .small
        check.allowsMixedState = true
        name.lineBreakMode = .byTruncatingMiddle
        detail.lineBreakMode = .byTruncatingMiddle
        detail.font = .systemFont(ofSize: 13)
        detail.textColor = .secondaryLabelColor
        symbol.imageScaling = .scaleProportionallyDown
        for view in [check, symbol, name, detail] { addSubview(view) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        super.layout()
        check.frame = NSRect(x: 1, y: (bounds.height - 18) / 2, width: 18, height: 18)
        symbol.frame = NSRect(x: 28, y: (bounds.height - 18) / 2, width: 18, height: 18)
        let inset: CGFloat = symbol.isHidden ? 49 : 55
        let width = max(0, bounds.width - inset - 4)
        name.frame = NSRect(x: inset, y: bounds.height / 2 + 2, width: width, height: 20)
        detail.frame = NSRect(x: inset, y: bounds.height / 2 - 20, width: width, height: 18)
    }
}
