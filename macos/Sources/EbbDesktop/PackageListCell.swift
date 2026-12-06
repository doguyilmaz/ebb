import AppKit

final class PackageListCell: NSTableCellView {
    let symbol = NSImageView()
    let name = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")
    let size = NSTextField(labelWithString: "")
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        name.font = .systemFont(ofSize: 15, weight: .medium); name.textColor = .labelColor
        detail.font = .systemFont(ofSize: 13); detail.textColor = .secondaryLabelColor
        size.font = .monospacedDigitSystemFont(ofSize: 14, weight: .regular); size.textColor = .labelColor; size.alignment = .right
        for label in [name, detail, size] { label.maximumNumberOfLines = 1; label.lineBreakMode = .byTruncatingMiddle; addSubview(label) }
        addSubview(symbol)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func configure(_ entry: PackageEntry) {
        name.stringValue = entry.name; detail.stringValue = entry.detail; size.stringValue = DiskFormat.bytes(entry.bytes)
        symbol.image = NSImage(systemSymbolName: entry.isCache ? "archivebox" : "shippingbox", accessibilityDescription: nil)
        symbol.contentTintColor = entry.isCache ? EbbTheme.nativeOrange : EbbTheme.nativeTide
        toolTip = entry.name + " · " + entry.detail + " · " + size.stringValue
        setAccessibilityLabel(toolTip)
    }
    override func layout() {
        super.layout()
        symbol.frame = CGRect(x: 18, y: 21, width: 20, height: 20)
        let textWidth = max(0, bounds.width - 158)
        name.frame = CGRect(x: 50, y: 33, width: textWidth, height: 21)
        detail.frame = CGRect(x: 50, y: 11, width: textWidth, height: 19)
        size.frame = CGRect(x: max(0, bounds.width - 96), y: 22, width: 80, height: 20)
    }
}
