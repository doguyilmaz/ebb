import AppKit
import QuartzCore
import SwiftUI

@MainActor
final class DiskMapNSView: NSView {
    var open: (String) -> Void = { _ in }
    var cleanupSelection: Binding<FilePathSet> = .constant([])
    var inspect: (String) -> Void = { _ in }
    var hover: (DiskChartPart?) -> Void = { _ in }
    var reveal: (String) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: $0)]) }
    var allowsLiveFileActions: () -> Bool = { true }
    var escape: (() -> Void)?
    var dismissCoveredDetails: (@MainActor () -> Void)?
    var keyboardFocusOnLayout: ((DiskMapNSView) -> Void)? {
        didSet { if keyboardFocusOnLayout != nil { needsLayout = true } }
    }
    var showContents: ((String) -> Void)? {
        didSet {
            if (oldValue == nil) != (showContents == nil) { accessibilityChanged = true; needsLayout = true }
        }
    }
    var locateContents: ((DiskMapHoverItem) -> Void)? {
        didSet {
            if (oldValue == nil) != (locateContents == nil) { accessibilityChanged = true; needsLayout = true }
        }
    }
    private(set) var geometryBuilds = 0
    private(set) var regions: [DiskMapRegion] = []
    private(set) var hitIndex = DiskMapHitIndex()
    private(set) var hierarchy = DiskMapHierarchy()
    private(set) var configuration: DiskMapConfiguration?
    private(set) var regionLayers: [DiskMapLayer] = []
    private(set) var generation = UUID()
    private(set) var isDetached = false
    private(set) var isInteractive = true
    let lens = DiskMapLens()
    var hovered: Int?
    struct KeyboardNavigation {
        let destination: String
        var returnBranch: String? = nil
    }
    var keyboardNavigation: KeyboardNavigation?
    private var layersByPath: [FilePathKey: DiskMapLayer] = [:]
    private var fileLabels = DiskMapFileLabels()
    private var renderedLayout: DiskMapLayoutKey?
    private var renderedInteractionRevision: Int?
    private var accessibleRegions: [DiskMapAccessibilityElement] = []
    private var tracking: NSTrackingArea?
    private var lastSize = CGSize.zero
    private var appearanceChanged = false
    private var accessibilityChanged = false
    private(set) var pathMorph: UUID?
    let centerReadout = DiskMapCenterReadout()
    private(set) var focusLabel: DiskMapFocusLabel?
    let hoverOwner = UUID()
    var hoverBinding: DiskMapHoverBinding?
    var linkedFocus: DiskMapHoverFocus?
    private(set) var hoverIndices: [DiskMapHoverItem: Int] = [:]
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { !isDetached && isInteractive }
    var readyForInteraction: Bool {
        !isDetached && isInteractive && configuration != nil && renderedLayout == configuration?.layoutKey && lastSize == bounds.size
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.isGeometryFlipped = true
        centerReadout.isHidden = true; addSubview(centerReadout)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Interactive disk map")
        setAccessibilityHelp("With keyboard focus on the map, use the arrow keys to highlight an item. Press Space to change its cleanup selection.")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ value: DiskMapConfiguration) {
        guard !isDetached, configuration != value else { return }
        if configuration?.interactionRevision != value.interactionRevision { keyboardNavigation = nil }
        if configuration?.layoutKey != value.layoutKey || configuration?.interactionRevision != value.interactionRevision {
            generation = UUID()
            retireAccessibility()
            accessibilityChanged = true
        }
        if configuration?.canGoUp != value.canGoUp { accessibilityChanged = true }
        configuration = value
        appearanceChanged = true
        if value.reduceMotion { removeAnimations() }
        needsLayout = true
    }

    func setInteractive(_ value: Bool) {
        guard !isDetached, isInteractive != value else { return }
        if !value {
            keyboardNavigation = nil
            disconnectHover()
            highlight(nil, animated: false, broadcast: false, controlsCursor: false)
        }
        generation = UUID()
        isInteractive = value
        retireAccessibility()
        accessibilityChanged = true
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard !isDetached, let configuration, bounds.width > 0, bounds.height > 0 else { return }
        let returnBranch: String?
        if renderedLayout != configuration.layoutKey || lastSize != bounds.size { returnBranch = rebuild() }
        else {
            returnBranch = nil
            if appearanceChanged { refreshRendering() }
            if accessibilityChanged { updateAccessibility() }
        }
        renderedInteractionRevision = configuration.interactionRevision
        applyLinkedHover()
        if let returnBranch, let index = regions.firstIndex(where: { $0.part.path.utf8.elementsEqual(returnBranch.utf8) && $0.part.node.kind == 0 }) {
            highlight(index, animated: false, controlsCursor: false)
        }
        updateCenterReadout()
        updateFocusLabel()
        if readyForInteraction, window != nil, let focus = keyboardFocusOnLayout {
            keyboardFocusOnLayout = nil
            focus(self)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil && keyboardFocusOnLayout != nil { needsLayout = true }
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        appearanceChanged = true; needsLayout = true
    }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        appearanceChanged = true; needsLayout = true
    }

    private func rebuild() -> String? {
        guard let configuration, let layer else { return nil }
        if let previous = renderedLayout, let hoverBinding,
           previous.mode != configuration.mode || previous.overviewStyle != configuration.overviewStyle {
            // A chart hover belongs to the old layout. A focused Contents row
            // still identifies the same item and can follow it to the new map.
            hoverBinding.state.clear(from: hoverBinding.lease)
        }
        let changedFolder = !FilePathKey.matches(renderedLayout?.base, configuration.base)
        let isKeyboardDestination = FilePathKey.matches(keyboardNavigation?.destination, configuration.base)
        let returnBranch: String?
        if changedFolder, isKeyboardDestination {
            returnBranch = keyboardNavigation?.returnBranch
        } else if changedFolder, let previous = renderedLayout,
                  renderedInteractionRevision == configuration.interactionRevision {
            returnBranch = FolderBreadcrumb.branch(containing: previous.base, under: configuration.base)
        } else {
            returnBranch = nil
        }
        // A folder change repartitions Blocks and Columns. Commit the new
        // tiles, labels and hit targets together so they stay aligned.
        // Rings can carry the folder's radial context across the transition.
        let changesMapView = changedFolder ? configuration.mode == .sunburst : renderedLayout?.unique != configuration.unique
        let animate = changesMapView && configuration.overviewStyle == .rings && renderedLayout?.overviewStyle == .rings && !regionLayers.isEmpty && lastSize == bounds.size && renderedLayout?.mode == configuration.mode &&
            !configuration.reduceMotion && !isKeyboardDestination
        if changedFolder { keyboardNavigation = nil }
        lastSize = bounds.size; renderedLayout = configuration.layoutKey
        appearanceChanged = false; geometryBuilds += 1
        let clearedHover = hovered != nil
        lens.clear()
        lens.clearFacets()
        hovered = nil; toolTip = nil; focusLabel?.isHidden = true
        let streams = configuration.overviewStyle == .flow ? OverviewFlow.streams(configuration, size: bounds.size) : []
        switch configuration.overviewStyle {
        case .flow: regions = streams.map(\.region)
        case .orbit, .mosaic: regions = OverviewPattern.regions(configuration, size: bounds.size)
        case .rings: regions = DiskMapGeometry.regions(configuration, size: bounds.size)
        }
        hitIndex = DiskMapHitIndex(regions, height: bounds.height)
        hierarchy = DiskMapHierarchy(regions)
        hoverIndices.removeAll(keepingCapacity: true)
        for (index, region) in regions.enumerated() { hoverIndices[region.part.hoverItem] = index }
        let previous = layersByPath
        layersByPath.removeAll(keepingCapacity: true); regionLayers.removeAll(keepingCapacity: true)
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let morph = animate ? UUID() : nil
        pathMorph = morph
        if let morph {
            CATransaction.setCompletionBlock { [weak self] in
                DispatchQueue.main.async { self?.completePathMorph(morph) }
            }
        }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let outline = EbbTheme.nativePanel.withAlphaComponent(0.3).cgColor
            let rectangular = configuration.mode != .sunburst
            var palette = DiskMapRectangularPalette(mode: configuration.mode)
            for region in regions {
                let existing = previous[region.part.layerKey]
                let shape = existing ?? DiskMapLayer()
                let animatesRegion = animate && existing != nil
                let presented = animatesRegion ? shape.presentation() : nil
                let presentedPath = animatesRegion ? presented?.path ?? shape.path : nil
                let presentedColor = animatesRegion ? presented?.fillColor ?? shape.fillColor : nil
                let fill = rectangular && !configuration.age ? palette.fill(for: region) : color(region, configuration: configuration)
                let ink = rectangular ? DiskMapInk.color(on: fill).cgColor : nil
                shape.frame = bounds; shape.path = region.shape
                if configuration.overviewStyle == .flow {
                    shape.mapDetail = streams[regionLayers.count].detail(scale: scale)
                } else if shape.mapDetail != nil { shape.mapDetail = nil }
                shape.fillColor = fill.cgColor
                shape.configureOutline(idle: outline, focus: ink.flatMap { $0.copy(alpha: 0.85) }, focused: false)
                // Hover belongs to the old map. Keep the folder morph, but retire
                // its old dimming target before reusing this layer for new geometry.
                shape.removeAnimation(forKey: "opacity")
                shape.contentsScale = scale; shape.opacity = 1
                if shape.superlayer == nil { layer.addSublayer(shape) }
                shape.zPosition = CGFloat(regionLayers.count)
                layersByPath[region.part.layerKey] = shape; regionLayers.append(shape)
                if configuration.overviewStyle.patterned {
                    OverviewPattern.render(region, on: shape, style: configuration.overviewStyle, scale: scale)
                } else if let presentedPath {
                    CATransaction.begin()
                    CATransaction.setDisableActions(false)
                    CATransaction.setAnimationDuration(0.22)
                    updateLabels(region, shape: shape, fill: fill, cachedInk: ink, scale: scale, configuration: configuration)
                    CATransaction.commit()
                    let morph = CABasicAnimation(keyPath: "path")
                    morph.fromValue = presentedPath; morph.toValue = region.shape
                    morph.duration = 0.22; morph.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    shape.add(morph, forKey: "folderPath")
                    if let presentedColor, presentedColor != shape.fillColor {
                        let tint = CABasicAnimation(keyPath: "fillColor")
                        tint.fromValue = presentedColor; tint.toValue = shape.fillColor
                        tint.duration = 0.22; tint.timingFunction = morph.timingFunction
                        shape.add(tint, forKey: "folderColor")
                    } else { shape.removeAnimation(forKey: "folderColor") }
                } else {
                    updateLabels(region, shape: shape, fill: fill, cachedInk: ink, scale: scale, configuration: configuration)
                    if existing != nil {
                        shape.removeAllAnimations(); shape.nameText?.removeAllAnimations(); shape.sizeText?.removeAllAnimations()
                    }
                }
            }
        }
        for (key, shape) in previous where layersByPath[key] == nil { shape.removeAllAnimations(); shape.removeFromSuperlayer() }
        if !animate { lens.finish(regions, layers: regionLayers, suppressed: configuration.mode == .sunburst || configuration.age) }
        CATransaction.commit()
        updateAccessibility()
        if clearedHover { hover(nil) }
        return returnBranch
    }

    private func refreshRendering() {
        guard let configuration else { return }
        appearanceChanged = false
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        CATransaction.begin(); CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let outline = EbbTheme.nativePanel.withAlphaComponent(0.3).cgColor
            let rectangular = configuration.mode != .sunburst
            var palette = DiskMapRectangularPalette(mode: configuration.mode)
            for (index, shape) in regionLayers.enumerated() {
                let region = regions[index]
                if configuration.overviewStyle.patterned {
                    shape.contentsScale = scale
                    OverviewPattern.render(region, on: shape, style: configuration.overviewStyle, scale: scale)
                    continue
                }
                let fill = rectangular && !configuration.age ? palette.fill(for: region) : color(region, configuration: configuration)
                let ink = rectangular || shape.nameText != nil ? DiskMapInk.color(on: fill).cgColor : nil
                shape.removeAnimation(forKey: "folderColor")
                shape.fillColor = fill.cgColor
                shape.configureOutline(idle: outline, focus: rectangular ? ink.flatMap { $0.copy(alpha: 0.85) } : nil,
                                       focused: rectangular && hovered == index)
                shape.contentsScale = scale
                for label in [shape.nameText, shape.sizeText].compactMap({ $0 }) {
                    label.foregroundColor = ink; label.contentsScale = scale
                }
            }
        }
        if pathMorph == nil {
            lens.finish(regions, layers: regionLayers, suppressed: configuration.mode == .sunburst || configuration.age)
            updateLens(animated: false)
        }
        CATransaction.commit()
    }

    func renderingLayer(for path: String) -> CALayer? {
        guard let region = regions.first(where: { $0.part.path.utf8.elementsEqual(path.utf8) && $0.part.node.kind < 3 }) else { return nil }
        return layersByPath[region.part.layerKey]
    }

    func updateFocusLabel() {
        guard let configuration, configuration.mode != .sunburst || configuration.overviewStyle == .mosaic,
              isInteractive, let hovered,
              regions.indices.contains(hovered),
              regionLayers[hovered].nameText?.isHidden != false ||
                (configuration.overviewStyle == .mosaic && regionLayers[hovered].sizeText?.isHidden != false) else {
            focusLabel?.isHidden = true
            return
        }
        let region = regions[hovered]
        let node = region.part.node
        let label = focusLabel ?? DiskMapFocusLabel()
        if focusLabel == nil {
            focusLabel = label
            addSubview(label)
        }
        label.show(name: node.mapTitle, size: DiskFormat.bytes(configuration.unique ? node.unique : node.alloc),
                   color: regionLayers[hovered].fillColor?.copy(alpha: 1), beside: region.shapeBounds, in: bounds)
    }
    private func color(_ region: DiskMapRegion, configuration: DiskMapConfiguration) -> NSColor {
        let part = region.part
        // Shape fills must be opaque: label contrast is calculated against this color.
        if configuration.age { return EbbTheme.nativeAgeColor(modified: part.node.modified, now: configuration.now) }
        guard part.node.kind < 3 else {
            return EbbTheme.nativePalette[7].blended(withFraction: 0.72, of: EbbTheme.nativePanel) ?? EbbTheme.nativePanel
        }
        let base = EbbTheme.nativeMapBranchColor(part.colorIndex, mode: configuration.mode)
        return base.blended(withFraction: min(0.4, 0.06 + CGFloat(part.depth - 1) * 0.09), of: EbbTheme.nativePanel) ?? base
    }
    private func updateLabels(_ region: DiskMapRegion, shape: DiskMapLayer, fill: NSColor, cachedInk: CGColor?,
                              scale: CGFloat, configuration: DiskMapConfiguration) {
        let rect = region.labelRect
        let compact = configuration.mode == .icicle && rect.height < 24
        guard rect.width > 60, rect.height >= (compact ? 16 : 19) else {
            shape.nameText?.isHidden = true
            shape.sizeText?.isHidden = true
            return
        }
        let ink = cachedInk ?? DiskMapInk.color(on: fill).cgColor
        let rectangular = configuration.mode != .sunburst
        let fontSize: CGFloat = compact ? 12 : rectangular ? 14 : 13
        let font = NSFont.systemFont(ofSize: fontSize, weight: .medium)
        let inline = inlineColumnSize(region, configuration: configuration, fontSize: fontSize)
        let nameWidth = inline.map { rect.width - $0.width - 10 } ?? rect.width
        let wraps = inline == nil && rectangular && rect.width >= 140 && rect.height >= 70
        let measured = wraps ? (region.part.node.mapTitle as NSString).boundingRect(
            with: CGSize(width: rect.width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font]
        ).height : 20
        let nameHeight: CGFloat = compact ? min(18, rect.height) : min(40, max(20, ceil(measured)))
        let label = shape.showNameText()
        let node = region.part.node
        label.string = rectangular && !wraps && (node.kind == 1 || node.kind == 2)
            ? fileLabels.label(node.mapTitle, width: nameWidth, font: font) : node.mapTitle
        label.font = font; label.fontSize = fontSize
        label.isWrapped = wraps
        label.truncationMode = rectangular || node.kind == 1 || node.kind == 2 ? .middle : .end
        label.foregroundColor = ink; label.contentsScale = scale; label.setAffineTransform(.identity)
        let y = compact ? rect.midY - nameHeight / 2 : rect.minY
        label.frame = CGRect(x: rect.minX, y: y, width: nameWidth, height: nameHeight)
        label.alignmentMode = configuration.mode == .sunburst ? .center : .left
        if configuration.mode == .sunburst { label.setAffineTransform(CGAffineTransform(rotationAngle: region.rotation)) }
        guard inline != nil || (region.showsSize && rect.height >= nameHeight + 4 + 19) else {
            shape.sizeText?.isHidden = true
            return
        }
        let value = shape.showSizeText()
        value.foregroundColor = ink; value.contentsScale = scale
        if let inline {
            value.string = inline.text
            value.font = inline.font; value.fontSize = inline.font.pointSize
            value.alignmentMode = .right
            value.frame = CGRect(x: rect.maxX - inline.width, y: y, width: inline.width, height: nameHeight)
        } else {
            value.string = DiskFormat.bytes(configuration.unique ? region.part.node.unique : region.part.node.alloc)
            let font = NSFont.systemFont(ofSize: rectangular ? 13 : 12)
            value.font = font; value.fontSize = font.pointSize
            value.alignmentMode = .left
            value.frame = CGRect(x: rect.minX, y: rect.minY + nameHeight + 4, width: rect.width, height: 19)
        }
    }

    private func inlineColumnSize(_ region: DiskMapRegion, configuration: DiskMapConfiguration, fontSize: CGFloat)
        -> (text: String, font: NSFont, width: CGFloat)? {
        guard configuration.mode == .icicle, !region.isBranch, region.labelRect.width >= 152 else { return nil }
        let font = NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .regular)
        let text = DiskFormat.bytes(configuration.unique ? region.part.node.unique : region.part.node.alloc)
        let width = ceil((text as NSString).size(withAttributes: [.font: font]).width) + 4
        guard region.labelRect.width - width >= 100 else { return nil }
        return (text, font, width)
    }

    override func updateTrackingAreas() {
        if let tracking { removeTrackingArea(tracking) }
        tracking = nil
        if !isDetached {
            let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
            addTrackingArea(area); tracking = area
        }
        super.updateTrackingAreas()
    }
    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseMoved(with event: NSEvent) { highlight(region(at: convert(event.locationInWindow, from: nil))) }
    override func mouseExited(with event: NSEvent) { highlight(nil) }
    override func mouseDown(with event: NSEvent) { handleMouseDown(event) }
    override func menu(for event: NSEvent) -> NSMenu? { contextMenu(event) }
    override func keyDown(with event: NSEvent) { if !handleKey(event) { super.keyDown(with: event) } }

    private func retireAccessibility() {
        for element in accessibleRegions { element.setAccessibilityEnabled(false) }
        accessibleRegions = []; setAccessibilityChildren([])
    }
    private func updateAccessibility() {
        retireAccessibility(); accessibilityChanged = false
        setAccessibilityHelp(locateContents == nil ?
            "With keyboard focus on the map, use the arrow keys to highlight an item. Press Space to change its cleanup selection." :
            "Use the arrow keys to highlight an item. Press Shift-Return to show its row in Contents, or Space to change its cleanup selection.")
        accessibleRegions = regions.map { region in
            let action = DiskMapAction(generation: generation, item: region.part.hoverItem)
            let element = DiskMapAccessibilityElement { [weak self] in self?.perform(action, keyboard: true) }
            let summary = region.part.node.isMapSummary
            let enabled = isInteractive && (region.part.node.kind < 3 || summary && showContents != nil)
            element.setAccessibilityRole(enabled ? .button : .staticText)
            element.setAccessibilityEnabled(enabled)
            let value = DiskFormat.bytes(configuration?.unique == true ? region.part.node.unique : region.part.node.alloc)
            let hint = summary && enabled ? "Browse folder contents" : region.part.node.cleanupProtection?.title
            element.setAccessibilityLabel("\(region.part.node.mapTitle), \(value)" + (hint.map { ". " + $0 } ?? ""))
            if configuration?.mode != .sunburst, region.part.node.kind == 1 || region.part.node.kind == 2 {
                element.setAccessibilityHelp(region.part.path)
            }
            element.setAccessibilityParent(self)
            element.setAccessibilityFrameInParentSpace(accessibilityParentFrame(region.shapeBounds))
            return element
        }
        if let configuration, configuration.mode == .sunburst, configuration.canGoUp {
            let token = generation
            let element = DiskMapAccessibilityElement { [weak self] in self?.goUp(generation: token, keyboard: true) }
            element.setAccessibilityRole(.button); element.setAccessibilityEnabled(isInteractive)
            element.setAccessibilityLabel("Parent folder")
            element.setAccessibilityParent(self)
            let radius = max(1, min(bounds.width, bounds.height) / 2 - 18) * 0.34
            element.setAccessibilityFrameInParentSpace(accessibilityParentFrame(CGRect(x: bounds.midX - radius, y: bounds.midY - radius, width: radius * 2, height: radius * 2)))
            accessibleRegions.append(element)
        }
        var children: [Any] = accessibleRegions
        if configuration?.mode == .sunburst, configuration?.overviewStyle.hasCenter == true { children.append(centerReadout) }
        setAccessibilityChildren(children)
    }

    private func accessibilityParentFrame(_ rect: CGRect) -> CGRect {
        // AppKit's accessibility parent frame has its origin at the bottom left.
        // The chart draws in top-left coordinates.
        CGRect(x: rect.minX - bounds.minX, y: bounds.maxY - rect.maxY, width: rect.width, height: rect.height)
    }
    private func removeAnimations() {
        lens.clear()
        pathMorph = nil
        for shape in regionLayers { shape.removeAllAnimations(); shape.nameText?.removeAllAnimations(); shape.sizeText?.removeAllAnimations() }
    }
    func completePathMorph(_ token: UUID) {
        guard pathMorph == token else { return }
        pathMorph = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lens.finish(regions, layers: regionLayers, suppressed: configuration?.mode == .sunburst || configuration?.age == true)
        updateLens(animated: false)
        CATransaction.commit()
    }
    func detach() {
        guard !isDetached else { return }
        isDetached = true; generation = UUID()
        lens.clearFacets()
        disconnectHover(); centerReadout.clear()
        retireAccessibility(); removeAnimations()
        if let tracking { removeTrackingArea(tracking) }; tracking = nil
        for shape in regionLayers { shape.removeFromSuperlayer() }
        regionLayers = []; layersByPath = [:]; regions = []; configuration = nil; renderedLayout = nil
        fileLabels = DiskMapFileLabels()
        hitIndex = DiskMapHitIndex()
        hierarchy = DiskMapHierarchy()
        hovered = nil; toolTip = nil; keyboardNavigation = nil
        focusLabel?.isHidden = true
        keyboardFocusOnLayout = nil
        hoverIndices.removeAll()
        pathMorph = nil
        cleanupSelection = .constant([])
        open = { _ in }; inspect = { _ in }; hover = { _ in }; reveal = { _ in }; escape = nil; showContents = nil
        locateContents = nil
        dismissCoveredDetails = nil
        allowsLiveFileActions = { false }
    }
}
