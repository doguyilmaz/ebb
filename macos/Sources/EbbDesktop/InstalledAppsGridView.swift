import AppKit

final class InstalledAppsGridView: NSCollectionView {
    private var revealPath: IndexPath?
    func reveal(_ path: IndexPath) { revealPath = path; needsLayout = true }
    func cancelReveal() { revealPath = nil }

    override func layout() {
        super.layout()
        guard let path = revealPath, bounds.width > 0, let scroll = enclosingScrollView, scroll.contentSize.height > 0 else { return }
        revealPath = nil
        // In AppKit, a horizontal edge is the top/bottom edge of the viewport.
        if path.item < numberOfItems(inSection: 0) { scrollToItems(at: [path], scrollPosition: .nearestHorizontalEdge) }
    }
}
