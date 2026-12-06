import AppKit

final class InstalledAppsGridView: NSCollectionView {
    private var target: (path: IndexPath, offset: CGFloat?)?
    func reveal(_ path: IndexPath, atOffset offset: CGFloat? = nil) {
        target = (path, offset)
        needsLayout = true
    }
    func cancelReveal() { target = nil }

    override func layout() {
        if let layout = collectionViewLayout as? NSCollectionViewFlowLayout, let scroll = enclosingScrollView {
            let viewport = scroll.contentView.bounds.width - scroll.contentInsets.left - scroll.contentInsets.right
            let width = min(bounds.width, viewport) - layout.sectionInset.left - layout.sectionInset.right - layout.minimumInteritemSpacing
            let size = NSSize(width: max(100, floor(width / 2)), height: 156)
            if size != layout.itemSize { layout.itemSize = size }
        }
        super.layout()
        guard let target, bounds.width > 0, let scroll = enclosingScrollView, scroll.contentSize.height > 0 else { return }
        self.target = nil
        let path = target.path
        guard path.item < numberOfItems(inSection: 0) else { return }
        if let offset = target.offset, let origin = layoutAttributesForItem(at: path)?.frame.minY,
           let native = scroll as? NativeFileScrollView {
            native.restore(to: origin + offset)
            return
        }
        // In AppKit, a horizontal edge is the top/bottom edge of the viewport.
        scrollToItems(at: [path], scrollPosition: .nearestHorizontalEdge)
    }
}
