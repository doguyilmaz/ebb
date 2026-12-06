import AppKit

final class PaletteResultCell: NSTableCellView {
    let symbol = NSImageView()
    let name = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")
    let size = NSTextField(labelWithString: "")
    let shortcut = PaletteReturnKeycap()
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
        size.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        size.textColor = .secondaryLabelColor
        size.alignment = .right
        size.isHidden = true
        for field in [name, detail, size] { field.lineBreakMode = .byTruncatingMiddle; field.maximumNumberOfLines = 1 }
        symbol.imageScaling = .scaleProportionallyDown
        symbol.contentTintColor = .secondaryLabelColor
        symbol.setAccessibilityElement(false)
        shortcut.setAccessibilityElement(false)
        for view in [symbol, name, detail, size, shortcut] { addSubview(view) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }
    override func layout() {
        super.layout()
        symbol.frame = CGRect(x: 14, y: 18, width: 20, height: 20)
        let width = max(0, bounds.width - 96)
        name.frame = CGRect(x: 47, y: detail.isHidden ? 18 : 31, width: width, height: 20)
        let sizeWidth = size.isHidden ? 0 : min(116, width / 3)
        let locationWidth = size.isHidden ? width : max(0, width - sizeWidth - 12)
        detail.frame = CGRect(x: 47, y: 8, width: locationWidth, height: 18)
        size.frame = CGRect(x: 47 + width - sizeWidth, y: 8, width: sizeWidth, height: 18)
        shortcut.frame = CGRect(x: bounds.width - 36, y: 17, width: 24, height: 22)
    }
}

final class PaletteReturnKeycap: NSView {
    private let glyph = NSImageView()
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        glyph.image = NSImage(systemSymbolName: "return", accessibilityDescription: nil)
        glyph.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 11, weight: .medium)
        glyph.contentTintColor = .secondaryLabelColor
        glyph.imageScaling = .scaleProportionallyDown
        addSubview(glyph)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        super.layout()
        glyph.frame = bounds.insetBy(dx: 5, dy: 4)
    }
    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5)
        EbbTheme.nativeRaised.setFill()
        path.fill()
        EbbTheme.nativeLine.setStroke()
        path.lineWidth = 1
        path.stroke()
    }
}
