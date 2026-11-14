import AppKit

final class DuplicateOutlineScrollView: NSScrollView {
    var restorePosition: CGFloat?
    var didScroll: ((CGFloat) -> Void)?

    override func layout() {
        super.layout()
        guard let position = restorePosition, contentSize.height > 0, documentView != nil else { return }
        restorePosition = nil
        contentView.scroll(to: NSPoint(x: 0, y: position))
        reflectScrolledClipView(contentView)
    }

    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        if restorePosition == nil { didScroll?(clipView.bounds.minY) }
    }
}
