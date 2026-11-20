import AppKit

final class OperationDateCell: NSTableCellView {
    let day = NSTextField(labelWithString: "")
    let time = NSTextField(labelWithString: "")
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        day.font = .systemFont(ofSize: 13); day.textColor = .secondaryLabelColor
        time.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular); time.textColor = .secondaryLabelColor
        for field in [day, time] { field.alignment = .right; field.lineBreakMode = .byTruncatingTail; field.maximumNumberOfLines = 1; addSubview(field) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func configure(_ value: String) {
        day.stringValue = DiskFormat.day(value)
        time.stringValue = DiskFormat.shortTime(value)
        toolTip = DiskFormat.date(value); setAccessibilityLabel(toolTip)
    }
    override func layout() {
        super.layout()
        day.frame = CGRect(x: 8, y: 34, width: max(0, bounds.width-24), height: 20)
        time.frame = CGRect(x: 8, y: 12, width: max(0, bounds.width-24), height: 18)
    }
}
