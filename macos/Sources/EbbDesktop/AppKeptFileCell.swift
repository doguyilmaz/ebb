import AppKit
import EbbCore

final class AppKeptFileCell: NSTableCellView {
    private let symbol = NSImageView()
    private let name = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    override init(frame: NSRect) {
        super.init(frame: frame)
        name.font = .systemFont(ofSize: 13, weight: .medium)
        detail.font = .systemFont(ofSize: 12); detail.textColor = .secondaryLabelColor
        for label in [name, detail] {
            label.maximumNumberOfLines = 1; label.lineBreakMode = .byTruncatingMiddle
            label.setAccessibilityElement(false); addSubview(label)
        }
        addSubview(symbol); setAccessibilityElement(true); setAccessibilityRole(.staticText)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func configure(_ location: ApplicationInspectionLocation) {
        let presentation = InspectedAppFilePresentation(location: location)
        let group = presentation.group
        name.stringValue = presentation.title
        detail.stringValue = location.relation == "entitlement" ? presentation.detail : group.rawValue
        symbol.image = NSImage(systemSymbolName: group.symbol, accessibilityDescription: nil); symbol.contentTintColor = group.nativeColor
        toolTip = location.path; setAccessibilityLabel(name.stringValue + ", " + detail.stringValue + ", kept. " + location.path)
    }
    override func layout() {
        super.layout()
        symbol.frame = CGRect(x: 19, y: 27, width: 18, height: 18)
        name.frame = CGRect(x: 47, y: 30, width: max(0, bounds.width - 62), height: 18)
        detail.frame = CGRect(x: 47, y: 11, width: max(0, bounds.width - 62), height: 17)
    }
}
