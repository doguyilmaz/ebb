import AppKit
import EbbCore

final class NativeFileCell: NSTableCellView {
    let check = NativeFileActionButton(checkboxWithTitle: "", target: nil, action: nil)
    let protectedMark = NSImageView()
    let symbol = NSImageView()
    let name = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        check.controlSize = .small
        protectedMark.image = NSImage(systemSymbolName: CleanupProtection.symbol, accessibilityDescription: nil)
        protectedMark.contentTintColor = .secondaryLabelColor
        protectedMark.isHidden = true
        name.font = .systemFont(ofSize: 15, weight: .medium)
        name.lineBreakMode = .byTruncatingMiddle
        name.textColor = .labelColor
        detail.font = .systemFont(ofSize: 13)
        detail.textColor = .secondaryLabelColor
        detail.lineBreakMode = .byTruncatingMiddle
        symbol.imageScaling = .scaleProportionallyDown
        for view in [check, protectedMark, symbol, name, detail] { addSubview(view) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        super.layout()
        let center = floor(bounds.midY)
        check.frame = CGRect(x: 14, y: 20, width: 18, height: 18)
        protectedMark.frame = check.frame
        symbol.frame = CGRect(x: 41, y: 19, width: 20, height: 20)
        detail.isHidden = detail.stringValue.isEmpty
        let leading = NativeFileColumnLayout.nameLeading
        let width = max(0, bounds.width - leading - 10)
        name.place(x: leading, baseline: center + NativeFileColumnLayout.primaryBaselineOffset, width: width, height: 20)
        detail.place(x: leading, baseline: center - 14, width: width, height: 18)
    }
}
