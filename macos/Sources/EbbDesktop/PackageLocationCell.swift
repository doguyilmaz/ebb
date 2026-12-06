import AppKit

final class PackageLocationCell: NSTableCellView {
    let name = NSTextField(labelWithString: "")
    let path = NSTextField(labelWithString: "")
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        name.font = .systemFont(ofSize: 14, weight: .medium); name.textColor = .labelColor
        path.font = .systemFont(ofSize: 13); path.textColor = .secondaryLabelColor
        for label in [name, path] { label.maximumNumberOfLines = 1; label.lineBreakMode = .byTruncatingMiddle; addSubview(label) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func configure(_ location: String) {
        name.stringValue = (location as NSString).lastPathComponent
        path.stringValue = location; toolTip = location; setAccessibilityLabel(location)
    }
    override func layout() {
        super.layout()
        name.frame = CGRect(x: 20, y: 30, width: max(0, bounds.width-40), height: 20)
        path.frame = CGRect(x: 20, y: 9, width: max(0, bounds.width-40), height: 19)
    }
}
