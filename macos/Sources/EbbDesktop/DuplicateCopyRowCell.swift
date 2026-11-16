import AppKit

/// One virtualized native cell owns the entire copy row. Its trailing controls
/// resize with the filename instead of moving between separately tiled columns.
final class DuplicateCopyRowCell: NSTableCellView {
    let nameCell = DuplicateFileNameCell()
    let metadataCell = DuplicateCopyMetadataCell()
    let keepCell = DuplicateActionCell()
    let finderCell = DuplicateActionCell()

    override init(frame: NSRect) {
        super.init(frame: frame)
        for view in [nameCell, metadataCell, keepCell, finderCell] { addSubview(view) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layout() {
        super.layout()
        let width = max(0, bounds.width)
        let gap = min(8, width / 8)
        let metadataWidth = min(140, width * 0.24)
        let keepWidth = min(112, width * 0.20)
        let finderWidth = min(38, width * 0.07)
        let nameWidth = max(0, width - metadataWidth - keepWidth - finderWidth - gap * 3)
        var x: CGFloat = 0
        for (view, width) in [(nameCell, nameWidth), (metadataCell, metadataWidth), (keepCell, keepWidth), (finderCell, finderWidth)] {
            view.frame = CGRect(x: x, y: 0, width: width, height: bounds.height)
            x += width + gap
        }
    }
}
