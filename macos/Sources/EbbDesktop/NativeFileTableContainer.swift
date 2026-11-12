import AppKit

final class NativeFileTableContainer: NSView {
    let scroll = NativeFileScrollView()
    let header = NativeFileHeaderView()
    override var isFlipped: Bool { true }
    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(scroll)
        addSubview(header)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        super.layout()
        header.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 32)
        scroll.frame = CGRect(x: 0, y: 32, width: bounds.width, height: max(0, bounds.height - 32))
        header.needsDisplay = true
    }
}
