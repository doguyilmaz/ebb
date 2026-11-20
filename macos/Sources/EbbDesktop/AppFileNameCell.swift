import AppKit

final class AppFileNameCell: NSTableCellView {
    var node: AppFileNode?
    let check = TideBezelButton(checkboxWithTitle: "", target: nil, action: nil)
    let symbol = NSImageView()
    let name = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        check.controlSize = .small
        name.lineBreakMode = .byTruncatingMiddle
        detail.lineBreakMode = .byTruncatingMiddle
        detail.font = .systemFont(ofSize: 13)
        symbol.imageScaling = .scaleProportionallyDown
        for view in [check, symbol, name, detail] { addSubview(view) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layout() {
        super.layout()
        check.frame = NSRect(x: 1, y: 20, width: 18, height: 18)
        symbol.frame = NSRect(x: 28, y: 20, width: 18, height: 18)
        name.frame = NSRect(x: 57, y: 31, width: max(0, bounds.width - 62), height: 20)
        detail.frame = NSRect(x: 57, y: 9, width: max(0, bounds.width - 62), height: 18)
    }
}
