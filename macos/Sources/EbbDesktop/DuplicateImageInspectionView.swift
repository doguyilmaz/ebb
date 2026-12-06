import AppKit
import EbbRuntime

/// Stable native viewport and compact overlay controls. Zooming changes only
/// the document transform, never the comparison card or surrounding layout.
final class DuplicateImageInspectionView: NSView {
    let scroll = DuplicatePreviewScrollView()
    let zoomOut = NSButton()
    let zoomIn = NSButton()
    let fit = NSButton(title: "Fit", target: nil, action: nil)
    private let controls = NSView()
    private weak var viewportLink: DuplicateImageViewportLink?
    private var viewportRequest: DuplicatePreviewRequest?

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(scroll)
        controls.wantsLayer = true
        controls.layer?.cornerRadius = 7
        addSubview(controls)
        for button in [zoomOut, fit, zoomIn] {
            button.isBordered = false
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.target = self
            controls.addSubview(button)
        }
        zoomOut.image = NSImage(systemSymbolName: "minus.magnifyingglass", accessibilityDescription: nil)
        zoomOut.imagePosition = .imageOnly
        zoomOut.action = #selector(smaller)
        zoomIn.image = NSImage(systemSymbolName: "plus.magnifyingglass", accessibilityDescription: nil)
        zoomIn.imagePosition = .imageOnly
        zoomIn.action = #selector(larger)
        fit.action = #selector(fitImage)
        scroll.changed = { [weak self] in self?.refreshControls() }
        scroll.toolTip = "Pinch or use + / − to zoom. Drag to pan; press 0 to fit. More detail loads on zoom, up to 2048 pixels. Use Show in Finder for the original."
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(image: NSImage, role: String, contentID: UUID? = nil, inspect: (() -> Void)? = nil) {
        scroll.setAccessibilityLabel("Image preview · " + role)
        scroll.setAccessibilityHelp(scroll.toolTip)
        scroll.previewImage.setAccessibilityLabel("Loaded preview · " + role)
        zoomOut.setAccessibilityLabel("Zoom out · " + role)
        zoomIn.setAccessibilityLabel("Zoom in · " + role)
        fit.setAccessibilityLabel("Fit preview · " + role)
        zoomOut.toolTip = "Zoom out · −"
        zoomIn.toolTip = "Zoom in · +"
        fit.toolTip = "Fit preview · 0"
        scroll.inspect = inspect
        scroll.configure(image: image, contentID: contentID)
        refreshControls()
    }

    func bindViewport(_ link: DuplicateImageViewportLink?, request: DuplicatePreviewRequest? = nil,
                      bookmark: PhotoInspectionBookmark? = nil) {
        guard viewportLink !== link || viewportRequest != request else {
            scroll.bindBookmark(bookmark)
            return
        }
        if let viewportRequest { viewportLink?.detach(scroll, for: viewportRequest) }
        viewportLink = link
        viewportRequest = request
        scroll.bindBookmark(bookmark)
        if let request { link?.attach(scroll, for: request) }
    }

    override func layout() {
        super.layout()
        scroll.frame = bounds
        let width = min(116, max(0, bounds.width - 12))
        let height = min(28, max(0, bounds.height - 12))
        controls.frame = NSRect(x: max(0, bounds.width - width - 6), y: min(6, max(0, bounds.height - height)), width: width, height: height)
        let buttonWidth = min(30, width / 3)
        zoomOut.frame = NSRect(x: 0, y: 0, width: buttonWidth, height: controls.bounds.height)
        fit.frame = NSRect(x: buttonWidth, y: 0, width: max(0, width - buttonWidth * 2), height: controls.bounds.height)
        zoomIn.frame = NSRect(x: width - buttonWidth, y: 0, width: buttonWidth, height: controls.bounds.height)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        effectiveAppearance.performAsCurrentDrawingAppearance {
            controls.layer?.backgroundColor = EbbTheme.nativePanel.withAlphaComponent(0.96).cgColor
        }
    }

    private func refreshControls() {
        let title = scroll.isFitted ? "Fit" : String(format: "%.1f×", scroll.magnification / scroll.fittedMagnification)
        if fit.title != title { fit.title = title }
        let accessibilityValue = scroll.isFitted ? "Fitted" : title + " relative to fit"
        if fit.accessibilityValue() as? String != accessibilityValue { fit.setAccessibilityValue(accessibilityValue) }
        zoomOut.isEnabled = scroll.magnification > scroll.fittedMagnification + 0.00001
        zoomIn.isEnabled = scroll.magnification < scroll.maxMagnification - 0.00001
    }

    @objc private func smaller() { scroll.zoom(by: 1 / 1.5) }
    @objc private func larger() { scroll.zoom(by: 1.5) }
    @objc private func fitImage() { scroll.fitPreview() }
}
