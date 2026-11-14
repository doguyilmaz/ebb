import AppKit

final class OperationDateCell: NSTableCellView {
    let day = NSTextField(labelWithString: "")
    let time = NSTextField(labelWithString: "")
    private static let standard = ISO8601DateFormatter()
    private static let fractional: ISO8601DateFormatter = {
        let value = ISO8601DateFormatter(); value.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return value
    }()
    private static let dayDisplay: DateFormatter = {
        let value = DateFormatter(); value.setLocalizedDateFormatFromTemplate("dMMMyyyy"); return value
    }()
    private static let timeDisplay: DateFormatter = {
        let value = DateFormatter(); value.timeStyle = .short; return value
    }()
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        day.font = .systemFont(ofSize: 13); day.textColor = .secondaryLabelColor
        time.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular); time.textColor = .secondaryLabelColor
        for field in [day, time] { field.alignment = .right; field.lineBreakMode = .byTruncatingTail; field.maximumNumberOfLines = 1; addSubview(field) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func configure(_ value: String) {
        if let date = Self.fractional.date(from: value) ?? Self.standard.date(from: value) { day.stringValue = Self.dayDisplay.string(from: date); time.stringValue = Self.timeDisplay.string(from: date) }
        else { day.stringValue = value; time.stringValue = "" }
        toolTip = DiskFormat.date(value); setAccessibilityLabel(toolTip)
    }
    override func layout() {
        super.layout()
        day.frame = CGRect(x: 8, y: 34, width: max(0, bounds.width-24), height: 20)
        time.frame = CGRect(x: 8, y: 12, width: max(0, bounds.width-24), height: 18)
    }
}
