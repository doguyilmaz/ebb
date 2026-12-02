import AppKit
import EbbRuntime

final class ImageCandidateCell: NSTableCellView {
    private static let rankFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    private let name = NSTextField(labelWithString: "")
    private let location = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private let ordinal = NSTextField(labelWithString: "")
    private var rankWidth: CGFloat = 24

    static func rankColumnWidth(for count: Int) -> CGFloat {
        let text = String(max(1, count)) as NSString
        return max(24, ceil(text.size(withAttributes: [.font: rankFont]).width) + 8)
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        name.font = .systemFont(ofSize: 14, weight: .medium)
        location.font = .systemFont(ofSize: 12); location.textColor = .secondaryLabelColor
        detail.font = .systemFont(ofSize: 12); detail.textColor = .secondaryLabelColor
        ordinal.font = Self.rankFont; ordinal.textColor = EbbTheme.nativeTide
        ordinal.alignment = .center
        ordinal.toolTip = "Similarity rank in all results"
        for field in [name, location, detail, ordinal] { field.maximumNumberOfLines = 1; field.lineBreakMode = .byTruncatingMiddle; addSubview(field) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func configure(_ item: ImageSimilarityComparison, position: Int, rankWidth: CGFloat) {
        let request = item.candidate, url = URL(fileURLWithPath: request.path)
        name.stringValue = url.lastPathComponent
        location.stringValue = url.deletingLastPathComponent().lastPathComponent
        detail.stringValue = DiskFormat.bytes(request.logicalBytes) + " · " + DiskFormat.fileDate(request.modified)
        ordinal.stringValue = String(position)
        self.rankWidth = rankWidth
        needsLayout = true
        toolTip = request.path
        setAccessibilityLabel("Similarity rank \(position), \(name.stringValue), \(detail.stringValue), \(request.path)")
    }
    override func layout() {
        super.layout()
        ordinal.frame = CGRect(x: 8, y: 35, width: rankWidth, height: 22)
        let textX = rankWidth + 11
        let width = max(0, bounds.width - textX - 14)
        name.frame = CGRect(x: textX, y: 46, width: width, height: 19)
        location.frame = CGRect(x: textX, y: 25, width: width, height: 17)
        detail.frame = CGRect(x: textX, y: 6, width: width, height: 17)
    }
}
