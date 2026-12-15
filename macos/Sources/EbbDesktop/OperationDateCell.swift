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
        let date = DiskFormat.parsedDate(value)
        let dayText = date.map(DiskFormat.day) ?? value
        let timeText = DiskFormat.shortTime(value)
        if day.stringValue != dayText { day.stringValue = dayText }
        if time.stringValue != timeText { time.stringValue = timeText }
        let label = date.map(DiskFormat.date) ?? value
        if toolTip != label { toolTip = label; setAccessibilityLabel(label) }
    }
    override func layout() {
        super.layout()
        day.place(x: 8, baseline: 40, width: max(0, bounds.width - 24), height: 20)
        time.place(x: 8, baseline: 18, width: max(0, bounds.width - 24), height: 18)
    }
}
