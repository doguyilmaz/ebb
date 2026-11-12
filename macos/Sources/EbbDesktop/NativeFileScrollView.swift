import AppKit

final class NativeFileScrollView: NSScrollView {
    var didScroll: ((CGFloat) -> Void)?
    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        didScroll?(clipView.bounds.minY)
    }
}
