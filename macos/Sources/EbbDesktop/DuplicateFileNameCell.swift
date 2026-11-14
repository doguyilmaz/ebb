import AppKit

final class DuplicateFileNameCell: NSTableCellView {
    let symbol = NSImageView()
    let name = NSTextField(labelWithString: "")
    let location = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        name.font = .systemFont(ofSize: 15, weight: .medium)
        name.textColor = .labelColor
        name.lineBreakMode = .byTruncatingMiddle
        location.font = .systemFont(ofSize: 13)
        location.textColor = .secondaryLabelColor
        location.lineBreakMode = .byTruncatingMiddle
        symbol.imageScaling = .scaleProportionallyDown
        for view in [symbol, name, location] { addSubview(view) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layout() {
        super.layout()
        let inset: CGFloat = symbol.isHidden ? 8 : 38
        symbol.frame = CGRect(x: 7, y: 22, width: 20, height: 20)
        name.frame = CGRect(x: inset, y: 34, width: max(0, bounds.width - inset - 12), height: 20)
        location.frame = CGRect(x: inset, y: 11, width: max(0, bounds.width - inset - 12), height: 18)
    }
}
