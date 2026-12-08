import AppKit

final class SearchFieldControl: NativeInputSurface {
    static let height: CGFloat = 24

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: Self.height) }

    override func layout() {
        super.layout()
        field.frame = bounds.insetBy(dx: 4, dy: 2)
    }
}
