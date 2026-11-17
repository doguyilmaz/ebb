import AppKit

final class DuplicatePreviewScrollView: NSScrollView {
    let previewImage = DuplicatePreviewImageView()
    private(set) var isFitted = true
    var changed: (() -> Void)?
    var inspect: (() -> Void)?
    private var contentID: UUID?
    private var lastViewportSize = NSSize.zero
    private var centerBeforeResize: NSPoint?

    override init(frame: NSRect) {
        super.init(frame: frame)
        contentView = DuplicatePreviewClipView()
        contentView.drawsBackground = false
        drawsBackground = false
        borderType = .noBorder
        automaticallyAdjustsContentInsets = false
        hasVerticalScroller = true; hasHorizontalScroller = true
        autohidesScrollers = true; scrollerStyle = .overlay
        verticalScroller?.controlSize = .small; horizontalScroller?.controlSize = .small
        verticalScrollElasticity = .none; horizontalScrollElasticity = .none
        allowsMagnification = true; minMagnification = 0.01; maxMagnification = 4
        previewImage.imageScaling = .scaleAxesIndependently
        previewImage.imageAlignment = .alignCenter
        documentView = previewImage
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var fittedMagnification: CGFloat {
        let size = previewImage.frame.size
        guard size.width > 0, size.height > 0, contentSize.width > 0, contentSize.height > 0 else { return 1 }
        return max(minMagnification, min(1, contentSize.width / size.width, contentSize.height / size.height))
    }

    func configure(image: NSImage, contentID: UUID? = nil) {
        guard previewImage.image !== image || self.contentID != contentID else { return }
        let upgrading = contentID != nil && self.contentID == contentID && previewImage.image != nil
        self.contentID = contentID
        previewImage.image = image
        // A higher-resolution bitmap paints into the same logical document.
        // Neither the zoom nor the inspected point moves as detail arrives.
        if upgrading { previewImage.needsDisplay = true; return }
        let size = image.size
        let factor = min(1, 768 / max(1, size.width, size.height))
        previewImage.frame = NSRect(origin: .zero, size: NSSize(
            width: size.width.isFinite ? max(1, size.width * factor) : 1,
            height: size.height.isFinite ? max(1, size.height * factor) : 1))
        isFitted = true
        needsLayout = true
    }

    override func setFrameSize(_ newSize: NSSize) {
        if newSize != frame.size, centerBeforeResize == nil {
            centerBeforeResize = NSPoint(x: contentView.bounds.midX, y: contentView.bounds.midY)
        }
        super.setFrameSize(newSize)
    }

    override func layout() {
        let previousSize = lastViewportSize
        let center = centerBeforeResize ?? NSPoint(x: contentView.bounds.midX, y: contentView.bounds.midY)
        centerBeforeResize = nil
        super.layout()
        let size = contentSize
        guard size.width > 0, size.height > 0 else { return }
        lastViewportSize = size
        if isFitted || magnification < fittedMagnification {
            fitPreview()
        } else if previousSize != size {
            scrollWithinImage(to: NSPoint(x: center.x - contentView.bounds.width / 2,
                                         y: center.y - contentView.bounds.height / 2))
            reflectScrolledClipView(contentView)
        }
    }

    func fitPreview() {
        isFitted = true
        let scale = fittedMagnification
        if abs(magnification - scale) > 0.00001 { magnification = scale }
        scrollWithinImage(to: NSPoint(x: (previewImage.frame.width - contentView.bounds.width) / 2,
                                     y: (previewImage.frame.height - contentView.bounds.height) / 2))
        reflectScrolledClipView(contentView)
        window?.invalidateCursorRects(for: previewImage)
    }

    func zoom(by factor: CGFloat, at point: NSPoint? = nil) {
        guard factor.isFinite, factor > 0 else { return }
        let value = min(maxMagnification, max(fittedMagnification, magnification * factor))
        guard value.isFinite else { return }
        if abs(value - fittedMagnification) < 0.00001 { fitPreview(); return }
        isFitted = false
        let center = point ?? NSPoint(x: contentView.bounds.midX, y: contentView.bounds.midY)
        setMagnification(value, centeredAt: center)
        reflectScrolledClipView(contentView)
        window?.invalidateCursorRects(for: previewImage)
        inspect?()
    }

    func toggleInspection(at point: NSPoint) {
        if isFitted { zoom(by: max(2, 1 / fittedMagnification), at: point) }
        else { fitPreview() }
    }

    func pan(by delta: NSSize) {
        guard delta.width.isFinite, delta.height.isFinite else { return }
        let origin = contentView.bounds.origin
        scrollWithinImage(to: NSPoint(x: origin.x + delta.width, y: origin.y + delta.height))
        reflectScrolledClipView(contentView)
    }

    private func scrollWithinImage(to origin: NSPoint) {
        let proposed = NSRect(origin: origin, size: contentView.bounds.size)
        contentView.scroll(to: contentView.constrainBoundsRect(proposed).origin)
    }

    override func magnify(with event: NSEvent) {
        // Native coordinate anchoring with bounded scale; no overshoot animation.
        zoom(by: 1 + event.magnification, at: contentView.convert(event.locationInWindow, from: nil))
    }

    override func smartMagnify(with event: NSEvent) {
        toggleInspection(at: contentView.convert(event.locationInWindow, from: nil))
    }

    override func keyDown(with event: NSEvent) {
        guard event.modifierFlags.intersection([.command, .control, .option]).isEmpty else {
            super.keyDown(with: event); return
        }
        switch event.charactersIgnoringModifiers {
        case "+", "=": zoom(by: 1.5)
        case "-": zoom(by: 1 / 1.5)
        case "0": fitPreview()
        default: super.keyDown(with: event)
        }
    }

    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        changed?()
    }
}
