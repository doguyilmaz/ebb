import AppKit

final class PaletteResultCell: NSTableCellView {
    let symbol = NSImageView()
    let name = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")
    let shortcut = NSImageView()
    override init(frame: NSRect) {
        super.init(frame: frame)
        autoresizingMask = [.width, .height]
        // Keep the labels in a separate layer from the row's custom
        // selection drawing when AppKit invalidates a reused row.
        wantsLayer = true
        name.font = .systemFont(ofSize: 15, weight: .medium)
        name.textColor = .labelColor
        detail.font = .systemFont(ofSize: 13)
        detail.textColor = .secondaryLabelColor
        for field in [name, detail] { field.lineBreakMode = .byTruncatingMiddle; field.maximumNumberOfLines = 1 }
        symbol.imageScaling = .scaleProportionallyDown
        symbol.contentTintColor = .secondaryLabelColor
        symbol.setAccessibilityElement(false)
        shortcut.image = NSImage(systemSymbolName: "return", accessibilityDescription: nil)
        shortcut.contentTintColor = .secondaryLabelColor
        shortcut.setAccessibilityElement(false)
        for view in [symbol, name, detail, shortcut] { addSubview(view) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }
    override func layout() {
        super.layout()
        symbol.frame = CGRect(x: 14, y: 18, width: 20, height: 20)
        let width = max(0, bounds.width - 86)
        name.frame = CGRect(x: 47, y: detail.isHidden ? 18 : 31, width: width, height: 20)
        detail.frame = CGRect(x: 47, y: 8, width: width, height: 18)
        shortcut.frame = CGRect(x: bounds.width - 28, y: 19, width: 16, height: 18)
    }
}
