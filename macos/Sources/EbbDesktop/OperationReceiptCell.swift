import AppKit

final class OperationReceiptCell: NSTableCellView {
    let symbol = NSImageView()
    let name = NSTextField(labelWithString: "")
    let location = NSTextField(labelWithString: "")
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        name.font = .systemFont(ofSize: 15, weight: .medium); name.textColor = .labelColor
        location.font = .systemFont(ofSize: 13); location.textColor = .secondaryLabelColor
        for label in [name, location] { label.lineBreakMode = .byTruncatingMiddle; label.maximumNumberOfLines = 1 }
        for view in [symbol, name, location] { addSubview(view) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func configure(_ receipt: OperationReceipt) {
        name.stringValue = receipt.name; location.stringValue = receipt.appSummary ?? receipt.location
        symbol.image = NSImage(systemSymbolName: receipt.symbol, accessibilityDescription: nil)
        symbol.contentTintColor = receipt.needsAttention ? EbbTheme.nativeOrange : receipt.restored ? EbbTheme.nativeTide : .secondaryLabelColor
        toolTip = receipt.operation.path
        setAccessibilityLabel([receipt.name, receipt.appSummary, receipt.statusTitle, receipt.operation.path].compactMap { $0 }.joined(separator: ", "))
    }
    override func layout() {
        super.layout()
        symbol.frame = CGRect(x: 18, y: 22, width: 20, height: 20)
        name.frame = CGRect(x: 48, y: 34, width: max(0, bounds.width - 60), height: 20)
        location.frame = CGRect(x: 48, y: 12, width: max(0, bounds.width - 60), height: 18)
    }
}
