import AppKit

final class DuplicatePreviewScrollView: NSScrollView {
    let previewImage = DuplicatePreviewImageView()
    private(set) var isFitted = true
    var changed: (() -> Void)?
    var inspect: (() -> Void)?
    var inspectionChanged: ((DuplicatePreviewPosition) -> Void)? {
        didSet { lastReportedPosition = nil }
    }
    private var lastReportedPosition: DuplicatePreviewPosition?
    private var pendingLinkedPosition: DuplicatePreviewPosition?
    private weak var bookmark: PhotoInspectionBookmark?
    private var isAdjustingPosition = false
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
        adjustPosition(notify: false) {
            if !upgrading && previewImage.image != nil { pendingLinkedPosition = nil }
            self.contentID = contentID
            previewImage.image = image
            // Higher-resolution detail paints into the same logical document.
            if upgrading { previewImage.needsDisplay = true; return }
            lastReportedPosition = nil
            let size = image.size
            let factor = min(1, 768 / max(1, size.width, size.height))
            previewImage.frame = NSRect(origin: .zero, size: NSSize(
                width: size.width.isFinite ? max(1, size.width * factor) : 1,
                height: size.height.isFinite ? max(1, size.height * factor) : 1))
            isFitted = true
            needsLayout = true
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        if newSize != frame.size, centerBeforeResize == nil {
            centerBeforeResize = NSPoint(x: contentView.bounds.midX, y: contentView.bounds.midY)
        }
        adjustPosition(notify: false) { super.setFrameSize(newSize) }
    }

    override func layout() {
        let wasAdjusting = isAdjustingPosition
        isAdjustingPosition = true
        defer { isAdjustingPosition = wasAdjusting }
        let previousSize = lastViewportSize
        let center = centerBeforeResize ?? NSPoint(x: contentView.bounds.midX, y: contentView.bounds.midY)
        centerBeforeResize = nil
        super.layout()
        let size = contentSize
        guard size.width > 0, size.height > 0 else { return }
        lastViewportSize = size
        if let pendingLinkedPosition {
            applyLinkedPosition(pendingLinkedPosition)
        } else if isFitted || magnification < fittedMagnification {
            fitPosition()
        } else if previousSize != size {
            scrollWithinImage(to: NSPoint(x: center.x - contentView.bounds.width / 2,
                                         y: center.y - contentView.bounds.height / 2))
            reflectScrolledClipView(contentView)
        }
    }

    func fitPreview() {
        pendingLinkedPosition = nil
        adjustPosition {
            fitPosition()
        }
    }

    private func fitPosition() {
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
        pendingLinkedPosition = nil
        let value = min(maxMagnification, max(fittedMagnification, magnification * factor))
        guard value.isFinite else { return }
        if abs(value - fittedMagnification) < 0.00001 { fitPreview(); return }
        adjustPosition {
            isFitted = false
            let center = point ?? NSPoint(x: contentView.bounds.midX, y: contentView.bounds.midY)
            setMagnification(value, centeredAt: center)
            reflectScrolledClipView(contentView)
            window?.invalidateCursorRects(for: previewImage)
        }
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

    var inspectionPosition: DuplicatePreviewPosition? {
        let size = previewImage.frame.size
        guard previewImage.image != nil, size.width > 0, size.height > 0,
              contentSize.width > 0, contentSize.height > 0 else { return nil }
        if isFitted { return DuplicatePreviewPosition(zoom: 1, center: CGPoint(x: 0.5, y: 0.5)) }
        let bounds = contentView.bounds
        let center = CGPoint(x: min(1, max(0, bounds.midX / size.width)),
                             y: min(1, max(0, bounds.midY / size.height)))
        return DuplicatePreviewPosition(zoom: magnification / fittedMagnification, center: center)
    }

    func applyLinkedPosition(_ position: DuplicatePreviewPosition, improveDetail: Bool = false) {
        guard let previous = inspectionPosition else { pendingLinkedPosition = position; return }
        pendingLinkedPosition = nil
        let target = min(maxMagnification, max(fittedMagnification, position.zoom * fittedMagnification))
        if previous == position { return }
        let increasesZoom = target - magnification > 0.00001
        let wasFitted = isFitted
        adjustPosition(notify: false) {
            if target <= fittedMagnification + 0.00001 {
                fitPosition()
            } else {
                isFitted = false
                let size = previewImage.frame.size
                let center = NSPoint(x: position.center.x * size.width, y: position.center.y * size.height)
                if abs(target - magnification) > 0.00001 { setMagnification(target, centeredAt: center) }
                scrollWithinImage(to: NSPoint(x: center.x - contentView.bounds.width / 2,
                                             y: center.y - contentView.bounds.height / 2))
                reflectScrolledClipView(contentView)
                if wasFitted { window?.invalidateCursorRects(for: previewImage) }
            }
        }
        lastReportedPosition = inspectionPosition
        bookmark?.position = isFitted ? nil : lastReportedPosition
        if improveDetail && increasesZoom { inspect?() }
    }

    func clearPendingLinkedPosition() { pendingLinkedPosition = nil }

    func bindBookmark(_ bookmark: PhotoInspectionBookmark?) {
        guard self.bookmark !== bookmark else { return }
        self.bookmark = bookmark
        pendingLinkedPosition = bookmark?.position
        if pendingLinkedPosition != nil { needsLayout = true }
    }

    private func adjustPosition(notify: Bool = true, _ update: () -> Void) {
        let wasAdjusting = isAdjustingPosition
        isAdjustingPosition = true
        update()
        isAdjustingPosition = wasAdjusting
        if notify { reportPosition() }
    }

    private func reportPosition() {
        guard !isAdjustingPosition, pendingLinkedPosition == nil, bookmark != nil || inspectionChanged != nil,
              let position = inspectionPosition,
              position != lastReportedPosition else { return }
        lastReportedPosition = position
        bookmark?.position = isFitted ? nil : position
        inspectionChanged?(position)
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
        reportPosition()
    }
}
