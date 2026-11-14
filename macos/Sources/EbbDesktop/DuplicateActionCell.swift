import AppKit

final class DuplicateActionCell: NSTableCellView {
    let button = DuplicateFileButton()

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(button)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layout() {
        super.layout()
        button.frame = CGRect(x: 4, y: (bounds.height - 30) / 2, width: max(0, bounds.width - 8), height: 30)
    }
}
