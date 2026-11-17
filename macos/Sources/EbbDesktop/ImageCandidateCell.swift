import AppKit
import EbbRuntime

final class ImageCandidateCell: NSTableCellView {
    private let name = NSTextField(labelWithString: "")
    private let location = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private let ordinal = NSTextField(labelWithString: "")
    override init(frame: NSRect) {
        super.init(frame: frame)
        name.font = .systemFont(ofSize: 14, weight: .medium)
        location.font = .systemFont(ofSize: 12); location.textColor = .secondaryLabelColor
        detail.font = .systemFont(ofSize: 12); detail.textColor = .secondaryLabelColor
        ordinal.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium); ordinal.textColor = EbbTheme.nativeTide
        ordinal.alignment = .center
        for field in [name, location, detail, ordinal] { field.maximumNumberOfLines = 1; field.lineBreakMode = .byTruncatingMiddle; addSubview(field) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func configure(_ item: ImageSimilarityComparison, position: Int) {
        let request = item.candidate, url = URL(fileURLWithPath: request.path)
        name.stringValue = url.lastPathComponent
        location.stringValue = url.deletingLastPathComponent().lastPathComponent
        detail.stringValue = DiskFormat.bytes(request.logicalBytes) + " · " + DiskFormat.fileDate(request.modified)
        ordinal.stringValue = String(position)
        needsLayout = true
        toolTip = request.path
        setAccessibilityLabel("\(position). \(name.stringValue), \(detail.stringValue), \(request.path)")
    }
    override func layout() {
        super.layout()
        let ordinalWidth: CGFloat = 52 // Fits the catalog limit of 20,000, including native text-cell insets.
        ordinal.frame = CGRect(x: 4, y: 35, width: ordinalWidth, height: 22)
        let textX = ordinalWidth + 10
        let width = max(0, bounds.width - textX - 9)
        name.frame = CGRect(x: textX, y: 46, width: width, height: 19)
        location.frame = CGRect(x: textX, y: 25, width: width, height: 17)
        detail.frame = CGRect(x: textX, y: 6, width: width, height: 17)
    }
}
