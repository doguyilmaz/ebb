import AppKit
import QuartzCore

extension DiskMapNSView {
    func highlight(_ index: Int?, animated: Bool = true, broadcast: Bool = true, controlsCursor: Bool = true) {
        guard readyForInteraction else { return }
        let index = index.flatMap { regions.indices.contains($0) ? $0 : nil }
        let part = index.map { regions[$0].part }
        let token = generation
        if broadcast, let binding = hoverBinding {
            if let part { binding.state.focus(part.hoverItem, from: binding.lease) }
            else { binding.state.clear(from: binding.lease) }
        }
        guard readyForInteraction, generation == token else { return }
        if controlsCursor {
            let actionable = part.map { $0.node.kind < 3 || $0.node.isMapSummary && showContents != nil } ?? false
            if actionable { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
        if !animated {
            for shape in regionLayers { shape.removeAnimation(forKey: "opacity") }
        }
        guard hovered != index else { return }
        hovered = index
        CATransaction.begin()
        CATransaction.setDisableActions(!animated || configuration?.reduceMotion == true)
        CATransaction.setAnimationDuration(0.12)
        for (i, shape) in regionLayers.enumerated() {
            let related = part.map { focus in
                let path = regions[i].part.path
                return path == focus.path || path.hasPrefix(focus.path + "/") || focus.path.hasPrefix(path + "/")
            } ?? true
            shape.opacity = related ? 1 : 0.4
        }
        CATransaction.commit()
        updateCenterReadout()
        hover(part)
        toolTip = part.map { "\($0.node.mapTitle) · \(DiskFormat.bytes(configuration?.unique == true ? $0.node.unique : $0.node.alloc))" + ($0.node.isMapSummary && showContents != nil ? " · Browse folder contents" : "") }
    }

    func region(at point: CGPoint) -> Int? {
        guard readyForInteraction, point.x.isFinite, point.y.isFinite else { return nil }
        if pathMorph == nil {
            return regions.indices.reversed().first { regions[$0].contains(point) }
        }
        return regions.indices.reversed().first { index in
            let rendered = regionLayers[index].presentation()?.path ?? regions[index].shape
            return rendered.contains(point)
        }
    }
    func handleMouseDown(_ event: NSEvent) {
        guard readyForInteraction, event.clickCount <= 1 else { return }
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        if let index = region(at: point) { perform(DiskMapAction(generation: generation, key: regions[index].part.layerKey), keyboard: false) }
        else if let configuration, configuration.mode == .sunburst, configuration.canGoUp,
                hypot(point.x - bounds.midX, point.y - bounds.midY) < max(1, min(bounds.width, bounds.height) / 2 - 18) * 0.34 {
            goUp(generation: generation, keyboard: false)
        }
    }
    func perform(_ action: DiskMapAction, keyboard: Bool) {
        guard let part = currentPart(action) else { return }
        if part.node.kind == 0 {
            keyboardDestination = keyboard ? part.path : nil
            open(part.path)
        } else if part.node.kind < 3 { inspect(part.path) }
        else if part.node.isMapSummary { showContents?(part.owningFolder) }
    }
    func goUp(generation token: UUID, keyboard: Bool) {
        guard readyForInteraction, generation == token, let configuration, configuration.canGoUp else { return }
        let parent = URL(fileURLWithPath: configuration.base).deletingLastPathComponent().path
        keyboardDestination = keyboard ? parent : nil
        open(parent)
    }
    private func currentPart(_ action: DiskMapAction) -> DiskChartPart? {
        guard readyForInteraction, action.generation == generation else { return nil }
        return regions.first { $0.part.layerKey == action.key }?.part
    }

    func contextMenu(_ event: NSEvent) -> NSMenu? {
        guard let index = region(at: convert(event.locationInWindow, from: nil)) else { return nil }
        let part = regions[index].part
        let menu = NSMenu()
        if part.node.isMapSummary {
            guard showContents != nil else { return nil }
            let item = NSMenuItem(title: "Browse folder contents", action: #selector(showSummary(_:)), keyEquivalent: "")
            item.target = self; item.representedObject = DiskMapAction(generation: generation, key: part.layerKey); menu.addItem(item)
        } else if part.node.kind < 3 {
            for (title, action) in [("Details", #selector(showDetails(_:))), ("Add to cleanup", #selector(selectItem(_:))), ("Show in Finder", #selector(revealItem(_:)))] {
                let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
                item.target = self; item.representedObject = DiskMapAction(generation: generation, key: part.layerKey); menu.addItem(item)
            }
        }
        return menu.items.isEmpty ? nil : menu
    }
    @objc private func showSummary(_ item: NSMenuItem) {
        if let action = item.representedObject as? DiskMapAction { perform(action, keyboard: false) }
    }
    @objc private func showDetails(_ item: NSMenuItem) {
        if let action = item.representedObject as? DiskMapAction, let part = currentPart(action), part.node.kind < 3 { inspect(part.path) }
    }
    @objc private func selectItem(_ item: NSMenuItem) {
        if let action = item.representedObject as? DiskMapAction, let part = currentPart(action), part.node.kind < 3 { select(part.path) }
    }
    @objc private func revealItem(_ item: NSMenuItem) {
        if let action = item.representedObject as? DiskMapAction, let part = currentPart(action), part.node.kind < 3 { reveal(part.path) }
    }
    func handleKey(_ event: NSEvent) -> Bool {
        guard readyForInteraction else { return false }
        if event.keyCode == 126, event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            goUp(generation: generation, keyboard: true); return true
        }
        switch event.keyCode {
        case 123, 126: highlight(max(0, (hovered ?? 1) - 1), animated: false, controlsCursor: false)
        case 124, 125: if !regions.isEmpty { highlight(min(regions.count - 1, (hovered ?? -1) + 1), animated: false, controlsCursor: false) }
        case 36: if let hovered { perform(DiskMapAction(generation: generation, key: regions[hovered].part.layerKey), keyboard: true) }
        case 53: if let escape { escape() } else { highlight(nil, animated: false) }
        default: return false
        }
        return true
    }
}
