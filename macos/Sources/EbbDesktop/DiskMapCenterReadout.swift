import AppKit

@MainActor
final class DiskMapCenterReadout: NSView {
    let title = NSTextField(labelWithString: "")
    let value = NSTextField(labelWithString: "")
    let unit = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")
    private let parentArrow = NSImageView()
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for field in [title, value, unit, detail] {
            field.alignment = .center; field.maximumNumberOfLines = 1; field.lineBreakMode = .byTruncatingMiddle
            field.isSelectable = false; addSubview(field)
        }
        title.font = .systemFont(ofSize: 13, weight: .medium); title.textColor = .secondaryLabelColor
        unit.font = .systemFont(ofSize: 12); unit.textColor = .secondaryLabelColor
        detail.font = .systemFont(ofSize: 13); detail.textColor = .secondaryLabelColor
        parentArrow.image = NSImage(systemSymbolName: "arrow.up", accessibilityDescription: nil)
        parentArrow.contentTintColor = .secondaryLabelColor; addSubview(parentArrow)
        setAccessibilityElement(true); setAccessibilityRole(.staticText); setAccessibilityChildren([])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func update(configuration: DiskMapConfiguration, size: CGSize, part: DiskChartPart?) {
        isHidden = !configuration.overviewStyle.hasCenter || configuration.mode != .sunburst || min(size.width, size.height) < 48
        guard !isHidden else { return }
        let hole = configuration.overviewStyle == .orbit ? OverviewPattern.innerRadius(size) : max(1, min(size.width, size.height) / 2 - 18) * 0.34
        let bytes = part.map { configuration.unique ? $0.node.unique : $0.node.alloc } ?? (configuration.unique ? configuration.root.unique : configuration.root.alloc)
        let name = part?.node.mapTitle ?? DiskFormat.locationName(configuration.base)
        title.stringValue = name; title.isHidden = hole < 48
        value.stringValue = DiskFormat.byteNumber(bytes)
        let baseSize: CGFloat = hole >= 48 ? 25 : 21
        let measured = (value.stringValue as NSString).size(withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: baseSize, weight: .medium)]).width
        value.font = .monospacedDigitSystemFont(ofSize: max(baseSize * 0.8, min(baseSize, baseSize * hole * 1.7 / max(1, measured))), weight: .medium)
        value.textColor = .labelColor; value.lineBreakMode = .byClipping
        unit.stringValue = DiskFormat.byteUnit(bytes)
        let showsDetail = part != nil && hole > 65
        detail.isHidden = !showsDetail
        let total = configuration.unique ? configuration.root.unique : configuration.root.alloc
        detail.stringValue = (Double(bytes) / Double(max(1, total))).formatted(.percent.precision(.fractionLength(0))) + " of this folder"
        parentArrow.isHidden = showsDetail || !configuration.canGoUp || hole < 48
        let width = hole * 1.7
        let hasAuxiliaryRow = hole > 65 || (configuration.canGoUp && hole >= 48)
        let height: CGFloat = (title.isHidden ? 0 : 24) + 44 + (hasAuxiliaryRow ? 22 : 0)
        frame = CGRect(x: size.width / 2 - width / 2, y: size.height / 2 - height / 2, width: width, height: height)
        var y: CGFloat = 0
        if !title.isHidden { title.frame = CGRect(x: 0, y: y, width: width, height: 18); y += 24 }
        value.frame = CGRect(x: 0, y: y, width: width, height: 29); y += 29
        unit.frame = CGRect(x: 0, y: y, width: width, height: 15); y += 15
        detail.frame = CGRect(x: 0, y: y + 4, width: width, height: 18)
        parentArrow.frame = CGRect(x: width / 2 - 6.5, y: y + 6, width: 13, height: 13)
        setAccessibilityLabel(name + ", " + DiskFormat.bytes(bytes) + (parentArrow.isHidden ? "" : ". Parent folder"))
    }
    func clear() {
        isHidden = true; for field in [title, value, unit, detail] { field.stringValue = "" }
        setAccessibilityLabel("")
    }
}
