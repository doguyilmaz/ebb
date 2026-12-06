import AppKit

/// A single visual readout for a focused tile whose own label does not fit.
/// The map and its caption already provide the corresponding accessibility text.
@MainActor
final class DiskMapFocusLabel: NSView {
    let name = NSTextField(labelWithString: "")
    let size = NSTextField(labelWithString: "")
    private let swatch = NSView()
    private static let height: CGFloat = 28
    private static let gap: CGFloat = 5

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.borderWidth = 1
        // The readout sits above the shape layers, even on the densest map.
        layer?.zPosition = 1_000_000
        name.font = .systemFont(ofSize: 13, weight: .semibold)
        size.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        size.textColor = .secondaryLabelColor
        size.alignment = .right
        for field in [name, size] {
            field.maximumNumberOfLines = 1
            field.lineBreakMode = .byTruncatingMiddle
            field.setAccessibilityElement(false)
            addSubview(field)
        }
        swatch.wantsLayer = true
        swatch.layer?.cornerRadius = 2
        swatch.setAccessibilityElement(false)
        addSubview(swatch)
        setAccessibilityElement(false)
        setAccessibilityChildren([])
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(name title: String, size amount: String, color: CGColor?, beside tile: CGRect, in bounds: CGRect) {
        let available = bounds.insetBy(dx: 4, dy: 4)
        let above = tile.minY - Self.gap - Self.height
        let below = tile.maxY + Self.gap
        guard available.width >= 135, above >= available.minY || below + Self.height <= available.maxY else {
            isHidden = true
            return
        }

        name.stringValue = title
        size.stringValue = amount
        let sizeWidth = ceil(size.singleLineWidth())
        let width = min(340, available.width, max(135, ceil(name.singleLineWidth()) + sizeWidth + 47))
        let y = above >= available.minY ? above : below
        let x = min(max(tile.minX, available.minX), available.maxX - width)
        frame = CGRect(x: x, y: y, width: width, height: Self.height)
        swatch.frame = CGRect(x: 9, y: 10, width: 8, height: 8)
        name.frame = CGRect(x: 24, y: 5, width: max(0, width - sizeWidth - 44), height: 19)
        size.frame = CGRect(x: width - sizeWidth - 9, y: 6, width: sizeWidth, height: 17)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = EbbTheme.nativePanel.cgColor
            layer?.borderColor = NSColor.separatorColor.cgColor
            swatch.layer?.backgroundColor = color
        }
        isHidden = false
    }
}
