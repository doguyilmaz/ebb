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
        let title = receipt.name
        let summary = receipt.appSummary
        name.stringValue = title
        let subtitle = summary ?? receipt.location
        if location.stringValue != subtitle { location.stringValue = subtitle }
        let image = EbbTheme.listSymbol(receipt.symbol)
        if symbol.image !== image { symbol.image = image }
        symbol.contentTintColor = receipt.needsAttention ? EbbTheme.nativeOrange : receipt.restored ? EbbTheme.nativeTide : .secondaryLabelColor
        toolTip = receipt.operation.path
        setAccessibilityLabel([title, summary, receipt.statusTitle, receipt.operation.path].compactMap { $0 }.joined(separator: ", "))
    }
    override func layout() {
        super.layout()
        symbol.frame = CGRect(x: 18, y: 22, width: 20, height: 20)
        name.place(x: 48, baseline: 40, width: max(0, bounds.width - 60), height: 20)
        location.place(x: 48, baseline: 18, width: max(0, bounds.width - 60), height: 18)
    }
}
