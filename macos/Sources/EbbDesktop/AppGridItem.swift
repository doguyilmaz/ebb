import AppKit

final class AppGridItem: NSCollectionViewItem {
    var tile: AppGridTile { view as! AppGridTile }
    override func loadView() { view = AppGridTile() }
    override var isSelected: Bool { didSet { tile.selected = isSelected } }
    override var highlightState: NSCollectionViewItem.HighlightState {
        didSet { tile.highlighted = highlightState == .forSelection }
    }
    override func prepareForReuse() { super.prepareForReuse(); tile.clear() }
}
