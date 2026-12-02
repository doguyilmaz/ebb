import AppKit

final class InstalledAppsGridView: NSCollectionView {
    private var revealPath: IndexPath?
    func reveal(_ path: IndexPath) { revealPath = path; needsLayout = true }
    func cancelReveal() { revealPath = nil }

    override func layout() {
        if let layout = collectionViewLayout as? NSCollectionViewFlowLayout, let scroll = enclosingScrollView {
            let viewport = scroll.contentView.bounds.width - scroll.contentInsets.left - scroll.contentInsets.right
            let width = min(bounds.width, viewport) - layout.sectionInset.left - layout.sectionInset.right - layout.minimumInteritemSpacing
            let size = NSSize(width: max(100, floor(width / 2)), height: 156)
            if size != layout.itemSize { layout.itemSize = size }
        }
        super.layout()
        guard let path = revealPath, bounds.width > 0, let scroll = enclosingScrollView, scroll.contentSize.height > 0 else { return }
        revealPath = nil
        // In AppKit, a horizontal edge is the top/bottom edge of the viewport.
        if path.item < numberOfItems(inSection: 0) { scrollToItems(at: [path], scrollPosition: .nearestHorizontalEdge) }
    }
}
