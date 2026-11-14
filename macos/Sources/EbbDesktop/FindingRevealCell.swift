import AppKit

final class FindingRevealCell: NSTableCellView {
    var path: String?
    let button = NSButton(image: NSImage(systemSymbolName: "arrow.up.forward.square", accessibilityDescription: nil)!, target: nil, action: nil)
    override init(frame: NSRect) {
        super.init(frame: frame)
        button.isBordered = false; button.bezelStyle = .inline
        button.contentTintColor = .secondaryLabelColor
        addSubview(button)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() { super.layout(); button.frame = NSRect(x: 2, y: (bounds.height - 24) / 2, width: 24, height: 24) }
}
