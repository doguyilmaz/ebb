import AppKit

final class FindingLocationCell: NSTableCellView {
    let name = NSTextField(labelWithString: "")
    let location = NSTextField(labelWithString: "")
    let protection = NSTextField(labelWithString: "")
    override init(frame: NSRect) {
        super.init(frame: frame)
        name.font = .systemFont(ofSize: 14, weight: .medium)
        name.lineBreakMode = .byTruncatingMiddle
        location.font = .systemFont(ofSize: 13)
        location.textColor = .secondaryLabelColor
        location.lineBreakMode = .byTruncatingMiddle
        protection.font = .systemFont(ofSize: 12, weight: .medium)
        protection.textColor = .secondaryLabelColor
        protection.lineBreakMode = .byTruncatingTail
        protection.alignment = .right
        protection.isHidden = true
        for view in [name, location, protection] { addSubview(view) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        super.layout()
        let width = max(0, bounds.width - 20)
        // The AppKit cell includes the insets used to draw its label.
        let labelWidth = protection.cell?.cellSize.width ?? protection.intrinsicContentSize.width
        let statusWidth = protection.isHidden ? 0 : min(ceil(labelWidth), floor(width * 0.48))
        let spacing: CGFloat = protection.isHidden ? 0 : 10
        name.frame = NSRect(x: 12, y: 28, width: max(0, width - statusWidth - spacing), height: 20)
        protection.frame = NSRect(x: 12 + width - statusWidth, y: 29, width: statusWidth, height: 18)
        location.frame = NSRect(x: 12, y: 7, width: width, height: 18)
    }
}
