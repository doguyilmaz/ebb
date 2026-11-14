import AppKit

final class OperationOutcomeCell: NSTableCellView {
    let title = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        title.font = .systemFont(ofSize: 14, weight: .medium)
        detail.font = .systemFont(ofSize: 12); detail.textColor = .secondaryLabelColor
        for field in [title, detail] { field.lineBreakMode = .byTruncatingTail; field.maximumNumberOfLines = 1; addSubview(field) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func configure(_ receipt: OperationReceipt) {
        title.stringValue = receipt.statusTitle
        title.textColor = receipt.operation.result != "done" ? EbbTheme.nativeOrange : receipt.restored ? EbbTheme.nativeTide : .labelColor
        detail.stringValue = receipt.hasReceiptWarning ? "History not saved" : receipt.restored && receipt.operation.action == "trash" ? "Earlier cleanup" : ""
        detail.textColor = receipt.hasReceiptWarning ? EbbTheme.nativeOrange : .secondaryLabelColor
        toolTip = [receipt.statusTitle, receipt.operation.logError ?? "", receipt.operation.error ?? ""].filter { !$0.isEmpty }.joined(separator: "\n")
        setAccessibilityLabel(receipt.statusTitle + (receipt.hasReceiptWarning ? ", history not saved" : ""))
    }
    override func layout() {
        super.layout()
        title.frame = CGRect(x: 8, y: detail.stringValue.isEmpty ? 23 : 34, width: max(0, bounds.width-18), height: 20)
        detail.frame = CGRect(x: 8, y: 12, width: max(0, bounds.width-18), height: 18)
    }
}
