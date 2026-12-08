import AppKit

/// One virtualized native cell owns the entire copy row. Its trailing controls
/// resize with the filename instead of moving between separately tiled columns.
final class DuplicateCopyRowCell: NSTableCellView {
    let nameCell = DuplicateFileNameCell()
    let metadataCell = DuplicateCopyMetadataCell()
    let keepCell = DuplicateActionCell()
    let reviewCell = DuplicateActionCell()
    let finderCell = DuplicateActionCell()
    let comparisonMarker = NSTextField(labelWithString: "Compared")

    override init(frame: NSRect) {
        super.init(frame: frame)
        let keep = keepCell.button
        keep.isBordered = false
        keep.font = .systemFont(ofSize: 13)
        keep.imagePosition = .imageLeading
        keep.alignment = .left
        keep.setButtonType(.radio)

        let review = reviewCell.button
        review.setButtonType(.switch)
        review.font = .systemFont(ofSize: 12)
        review.title = "Remove"
        review.toolTip = "Clear to leave this copy in place. Nothing changes until you confirm."

        let finder = finderCell.button
        finder.isBordered = false
        finder.title = ""
        finder.imagePosition = .imageOnly
        finder.image = NSImage(systemSymbolName: "arrow.up.forward.square", accessibilityDescription: nil)
        finder.contentTintColor = .secondaryLabelColor
        finder.toolTip = "Show in Finder"
        comparisonMarker.font = .systemFont(ofSize: 12, weight: .medium)
        comparisonMarker.textColor = EbbTheme.nativeTide
        comparisonMarker.isHidden = true
        comparisonMarker.toolTip = "This extra copy appears beside the kept copy."
        reviewCell.isHidden = true
        for view in [nameCell, metadataCell, keepCell, reviewCell, finderCell, comparisonMarker] { addSubview(view) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layout() {
        super.layout()
        let width = max(0, bounds.width)
        let gap = min(6, width / 8)
        let metadataWidth = min(140, width * 0.20)
        let keepWidth = min(100, width * 0.185)
        let finderWidth = min(32, width * 0.07)
        let reviewWidth = reviewCell.isHidden ? 0 : min(76, width * 0.15)
        let reviewGap = reviewCell.isHidden ? 0 : gap
        let nameWidth = max(0, width - metadataWidth - keepWidth - reviewWidth - finderWidth - gap * 3 - reviewGap)
        let hideSymbol = nameWidth < 236
        if nameCell.symbol.isHidden != hideSymbol {
            nameCell.symbol.isHidden = hideSymbol
            nameCell.needsLayout = true
        }
        var x: CGFloat = 0
        for (view, width) in [(nameCell, nameWidth), (metadataCell, metadataWidth), (keepCell, keepWidth),
                              (reviewCell, reviewWidth), (finderCell, finderWidth)] {
            let bottomInset: CGFloat = view === keepCell ? min(16, bounds.height) : 0
            view.frame = CGRect(x: x, y: bottomInset, width: width, height: bounds.height - bottomInset)
            x += width + (view === reviewCell ? reviewGap : gap)
        }
        comparisonMarker.frame = CGRect(x: keepCell.frame.minX + 4, y: 2, width: max(0, keepWidth - 8), height: 17)
    }
}
