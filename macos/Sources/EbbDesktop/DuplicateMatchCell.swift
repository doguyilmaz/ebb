import AppKit

final class DuplicateMatchCell: NSTableCellView {
    let symbol = NSImageView()
    let name = NSTextField(labelWithString: "")
    let folder = NSTextField(labelWithString: "")
    let summary = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        name.font = .systemFont(ofSize: 15, weight: .medium)
        name.textColor = .labelColor
        folder.font = .systemFont(ofSize: 12); folder.textColor = .secondaryLabelColor
        summary.font = .systemFont(ofSize: 13); summary.textColor = .secondaryLabelColor
        for label in [name, folder, summary] { label.lineBreakMode = .byTruncatingMiddle }
        symbol.imageScaling = .scaleProportionallyDown
        for view in [symbol, name, folder, summary] { addSubview(view) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layout() {
        super.layout()
        symbol.frame = CGRect(x: 7, y: 52, width: 20, height: 20)
        let width = max(0, bounds.width - 50)
        name.frame = CGRect(x: 38, y: 52, width: width, height: 20)
        folder.frame = CGRect(x: 38, y: 31, width: width, height: 17)
        summary.frame = CGRect(x: 38, y: 10, width: width, height: 18)
    }
}
