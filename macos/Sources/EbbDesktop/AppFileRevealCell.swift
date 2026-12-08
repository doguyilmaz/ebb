import AppKit

final class AppFileRevealCell: NSTableCellView {
    var node: AppFileNode?
    let button = NSButton()

    override init(frame: NSRect) {
        super.init(frame: frame)
        button.isBordered = false
        button.image = NSImage(systemSymbolName: "arrow.up.forward.square", accessibilityDescription: nil)
        button.contentTintColor = .secondaryLabelColor
        addSubview(button)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        super.layout()
        button.frame = NSRect(x: 0, y: (bounds.height - 28) / 2, width: 28, height: 28)
    }
}
