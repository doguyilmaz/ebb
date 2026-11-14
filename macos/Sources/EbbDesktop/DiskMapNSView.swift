import AppKit
import QuartzCore

@MainActor
final class DiskMapNSView: NSView {
    var open: (String) -> Void = { _ in }
    var select: (String) -> Void = { _ in }
    var inspect: (String) -> Void = { _ in }
    var hover: (DiskChartPart?) -> Void = { _ in }
    var escape: (() -> Void)?
    private(set) var geometryBuilds = 0
    private(set) var regions: [DiskMapRegion] = []
    private var configuration: DiskMapConfiguration?
    private var regionLayers: [DiskMapLayer] = []
    private var layersByPath: [String: DiskMapLayer] = [:]
    private var renderedMode: ExplorerMode?
    private var accessibleRegions: [DiskMapAccessibilityElement] = []
    private var tracking: NSTrackingArea?
    private var hovered: Int?
    private var lastSize = CGSize.zero
    private var dataChanged = false
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.isGeometryFlipped = true
        setAccessibilityRole(.group)
        setAccessibilityLabel("Interactive disk map")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ value: DiskMapConfiguration) {
        guard configuration != value else { return }
        configuration = value
        dataChanged = true
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard bounds.width > 0, bounds.height > 0, dataChanged || lastSize != bounds.size else { return }
        rebuild()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        dataChanged = true
        needsLayout = true
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        dataChanged = true
        needsLayout = true
    }

    private func rebuild() {
        guard let configuration, let layer else { return }
        let animate = dataChanged && !regionLayers.isEmpty && lastSize == bounds.size && renderedMode == configuration.mode && !configuration.reduceMotion
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        lastSize = bounds.size
        renderedMode = configuration.mode
        dataChanged = false
        geometryBuilds += 1
        let clearedHover = hovered != nil
        hovered = nil
        toolTip = nil
        regions = DiskMapGeometry.regions(configuration, size: bounds.size)
        let previous = layersByPath
        layersByPath.removeAll(keepingCapacity: true)
        regionLayers.removeAll(keepingCapacity: true)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            for region in regions {
                let key = "\(region.part.node.kind):" + region.part.path
                let existing = previous[key]
                let shape = existing ?? DiskMapLayer()
                let presented = shape.presentation()?.path ?? shape.path
                shape.frame = bounds
                shape.path = region.shape
                shape.fillColor = color(region.part, configuration: configuration).cgColor
                shape.strokeColor = EbbTheme.nativePanel.withAlphaComponent(0.3).cgColor
                shape.lineWidth = 0.6
                shape.contentsScale = scale
                shape.opacity = 1
                if shape.superlayer == nil { layer.addSublayer(shape) }
                shape.zPosition = CGFloat(regionLayers.count)
                layersByPath[key] = shape
                regionLayers.append(shape)
                CATransaction.begin()
                CATransaction.setDisableActions(!animate || existing == nil)
                CATransaction.setAnimationDuration(0.22)
                updateLabels(region, shape: shape, scale: scale, configuration: configuration)
                CATransaction.commit()
                if animate, let presented, existing != nil {
                    let morph = CABasicAnimation(keyPath: "path")
                    morph.fromValue = presented
                    morph.toValue = region.shape
                    morph.duration = 0.22
                    morph.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    shape.add(morph, forKey: "folderPath")
                } else { shape.removeAnimation(forKey: "folderPath") }
            }
        }
        for (path, shape) in previous where layersByPath[path] == nil { shape.removeFromSuperlayer() }
        CATransaction.commit()
        updateAccessibility()
        if clearedHover { hover(nil) }
    }

    func renderingLayer(for path: String) -> CALayer? {
        guard let region = regions.first(where: { $0.part.path == path && $0.part.node.kind < 3 }) else { return nil }
        return layersByPath["\(region.part.node.kind):" + path]
    }

    private func color(_ part: DiskChartPart, configuration: DiskMapConfiguration) -> NSColor {
        guard part.node.kind < 3 else { return .tertiaryLabelColor }
        let base: NSColor
        if configuration.age {
            base = EbbTheme.nativeAgeColor(modified: part.node.modified, now: configuration.now)
        } else {
            base = EbbTheme.nativePalette[part.colorIndex % EbbTheme.nativePalette.count]
        }
        return base.blended(withFraction: min(0.4, 0.06 + CGFloat(part.depth - 1) * 0.09), of: EbbTheme.nativePanel) ?? base
    }

    private func updateLabels(_ region: DiskMapRegion, shape: DiskMapLayer, scale: CGFloat, configuration: DiskMapConfiguration) {
        let rect = region.labelRect
        let visible = rect.width > 60 && rect.height >= 19
        shape.nameText.isHidden = !visible
        shape.sizeText.isHidden = !visible || !region.showsSize || rect.height < 44
        guard visible else { return }
        let ink = DiskMapInk.color(on: color(region.part, configuration: configuration))
        let label = shape.nameText
        label.string = region.part.node.name
        label.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        label.fontSize = 13
        label.foregroundColor = ink.cgColor
        label.contentsScale = scale
        label.setAffineTransform(.identity)
        label.frame = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 20)
        label.alignmentMode = configuration.mode == .sunburst ? .center : .left
        if configuration.mode == .sunburst { label.setAffineTransform(CGAffineTransform(rotationAngle: region.rotation)) }
        let value = shape.sizeText
        value.string = DiskFormat.bytes(configuration.unique ? region.part.node.unique : region.part.node.alloc)
        value.font = NSFont.systemFont(ofSize: 12)
        value.fontSize = 12
        value.foregroundColor = ink.cgColor
        value.contentsScale = scale
        value.frame = CGRect(x: rect.minX, y: rect.minY + 23, width: rect.width, height: 19)
    }

    override func updateTrackingAreas() {
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracking = area
        super.updateTrackingAreas()
    }

    override func mouseMoved(with event: NSEvent) { highlight(region(at: convert(event.locationInWindow, from: nil))) }
    override func mouseExited(with event: NSEvent) { highlight(nil) }
    func highlight(_ index: Int?) {
        let index = index.flatMap { regions.indices.contains($0) ? $0 : nil }
        guard hovered != index else { return }
        hovered = index
        let part = index.map { regions[$0].part }
        CATransaction.begin()
        CATransaction.setAnimationDuration(configuration?.reduceMotion == true ? 0 : 0.12)
        for (i, shape) in regionLayers.enumerated() {
            let related = part.map { focus in
                let path = regions[i].part.path
                return path == focus.path || path.hasPrefix(focus.path + "/") || focus.path.hasPrefix(path + "/")
            } ?? true
            shape.opacity = related ? 1 : 0.4
        }
        CATransaction.commit()
        hover(part)
        toolTip = part.map { "\($0.node.name) · \(DiskFormat.bytes(configuration?.unique == true ? $0.node.unique : $0.node.alloc))" }
        if part?.node.kind ?? 3 < 3 { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
    }

    private func region(at point: CGPoint) -> Int? {
        regions.indices.reversed().first { index in
            let rendered = regionLayers[index].presentation()?.path ?? regions[index].shape
            return rendered.contains(point)
        }
    }
    override func mouseDown(with event: NSEvent) {
        guard event.clickCount <= 1 else { return }
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        if let index = region(at: point) { activate(regions[index].part) }
        else if let configuration, configuration.mode == .sunburst, configuration.canGoUp,
                hypot(point.x - bounds.midX, point.y - bounds.midY) < min(bounds.width, bounds.height) * 0.17 {
            open(URL(fileURLWithPath: configuration.base).deletingLastPathComponent().path)
        }
    }
    private func activate(_ part: DiskChartPart) {
        if part.node.kind == 0 { open(part.path) }
        else if part.node.kind < 3 { inspect(part.path) }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let index = region(at: convert(event.locationInWindow, from: nil)), regions[index].part.node.kind < 3 else { return nil }
        let part = regions[index].part
        let menu = NSMenu()
        for (title, action) in [("Details", #selector(showDetails(_:))), ("Add to cleanup", #selector(selectItem(_:))), ("Show in Finder", #selector(reveal(_:)))] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = part.path
            menu.addItem(item)
        }
        return menu
    }
    @objc private func showDetails(_ item: NSMenuItem) { if let path = item.representedObject as? String { inspect(path) } }
    @objc private func selectItem(_ item: NSMenuItem) { if let path = item.representedObject as? String { select(path) } }
    @objc private func reveal(_ item: NSMenuItem) { if let path = item.representedObject as? String { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) } }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123, 126: highlight(max(0, (hovered ?? 1) - 1))
        case 124, 125: if !regions.isEmpty { highlight(min(regions.count - 1, (hovered ?? -1) + 1)) }
        case 36: if let hovered { activate(regions[hovered].part) }
        case 53: if let escape { escape() } else { highlight(nil) }
        default: super.keyDown(with: event)
        }
    }

    private func updateAccessibility() {
        accessibleRegions = regions.filter { $0.part.node.kind < 3 }.map { region in
            let element = DiskMapAccessibilityElement { [weak self, part = region.part] in self?.activate(part) }
            element.setAccessibilityRole(.button)
            element.setAccessibilityEnabled(true)
            element.setAccessibilityLabel("\(region.part.node.name), \(DiskFormat.bytes(configuration?.unique == true ? region.part.node.unique : region.part.node.alloc))")
            element.setAccessibilityParent(self)
            element.setAccessibilityFrameInParentSpace(region.shape.boundingBoxOfPath)
            return element
        }
        setAccessibilityChildren(accessibleRegions)
    }
}
