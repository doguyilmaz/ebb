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
    func configure(_ receipt: OperationReceipt, groupedRestore: Bool = false) {
        let status = receipt.restored && receipt.operation.action == "undo" ? receipt.actionTitle : receipt.statusTitle
        if title.stringValue != status { title.stringValue = status }
        title.textColor = receipt.operation.result != "done" ? EbbTheme.nativeOrange : receipt.restored ? EbbTheme.nativeTide : .labelColor
        let subtitle: String
        if receipt.hasReceiptWarning { subtitle = "History not saved" }
        else if receipt.restored && receipt.operation.action == "trash" && !groupedRestore { subtitle = receipt.actionTitle }
        else { subtitle = "" }
        if detail.stringValue != subtitle {
            if detail.stringValue.isEmpty != subtitle.isEmpty { needsLayout = true }
            detail.stringValue = subtitle
        }
        detail.textColor = receipt.hasReceiptWarning ? EbbTheme.nativeOrange : .secondaryLabelColor
        let labels = [status, subtitle].filter { !$0.isEmpty }
        let hint = (labels + [receipt.operation.logError ?? "", receipt.operation.error ?? ""]).filter { !$0.isEmpty }.joined(separator: "\n")
        if toolTip != hint { toolTip = hint }
        setAccessibilityLabel(labels.joined(separator: ", "))
    }
    override func layout() {
        super.layout()
        detail.isHidden = detail.stringValue.isEmpty
        title.place(x: 8, baseline: detail.isHidden ? floor(bounds.midY) - 4 : 40, width: max(0, bounds.width - 18), height: 20)
        detail.place(x: 8, baseline: 18, width: max(0, bounds.width - 18), height: 18)
    }
}
