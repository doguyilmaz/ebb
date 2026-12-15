import AppKit
import QuartzCore
import SwiftUI

extension DiskMapNSView {
    private struct CleanupCommand {
        let target: DiskMapAction
        let include: Bool
    }

    func updateLens(animated: Bool) {
        guard configuration?.mode != .sunburst, configuration?.age == false, pathMorph == nil, let hovered, regions.indices.contains(hovered) else {
            lens.clear()
            return
        }
        lens.show(regions[hovered], on: regionLayers[hovered], animated: animated && configuration?.reduceMotion != true)
    }

    func highlight(_ index: Int?, animated: Bool = true, broadcast: Bool = true, controlsCursor: Bool = true) {
        guard readyForInteraction else { return }
        let index = index.flatMap { regions.indices.contains($0) ? $0 : nil }
        if broadcast, index == nil, let binding = hoverBinding, let current = binding.state.current,
           current.lease != binding.lease {
            if controlsCursor { NSCursor.arrow.set() }
            return
        }
        let part = index.map { regions[$0].part }
        let token = generation
        let rings = configuration?.mode == .sunburst
        if rings && !animated {
            for shape in regionLayers { shape.removeAnimation(forKey: "opacity") }
        }
        let changed = hovered != index
        if changed {
            let previousIndex = hovered
            hovered = index
            CATransaction.begin()
            CATransaction.setDisableActions(!rings || !animated || configuration?.reduceMotion == true)
            if rings {
                CATransaction.setAnimationDuration(0.12)
                let previous = hierarchy.related(to: previousIndex)
                let current = hierarchy.related(to: index)
                for index in previous.subtracting(current) { regionLayers[index].opacity = 0.4 }
                for index in current.subtracting(previous) { regionLayers[index].opacity = 1 }
            } else {
                if let previousIndex { regionLayers[previousIndex].setOutlineFocused(false) }
                if let index { regionLayers[index].setOutlineFocused(true) }
            }
            CATransaction.commit()
            updateLens(animated: animated)
            updateCenterReadout()
            updateFocusLabel()
        }
        // Paint before notifying the link. It sends the same focus back to
        // this map, where it should preserve the caller's animation choice.
        if broadcast, let binding = hoverBinding {
            if let part { binding.state.focus(part.hoverItem, from: binding.lease) }
            else { binding.state.clear(from: binding.lease) }
        }
        guard readyForInteraction, generation == token, hovered == index else { return }
        if controlsCursor {
            let actionable = part.map { $0.node.kind < 3 || $0.node.isMapSummary && showContents != nil } ?? false
            if actionable { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
        guard changed else { return }
        hover(part)
        toolTip = part.map { part in
            let bytes = configuration?.unique == true ? part.node.unique : part.node.alloc
            let title = "\(part.node.mapTitle) · \(DiskFormat.bytes(bytes))"
            if part.node.isMapSummary && showContents != nil { return title + " · Browse folder contents" }
            if !rings, part.node.kind == 1 || part.node.kind == 2 { return title + "\n" + part.path }
            return title
        }
    }

    func region(at point: CGPoint) -> Int? {
        guard readyForInteraction, point.x.isFinite, point.y.isFinite else { return nil }
        if pathMorph == nil {
            return hitIndex.region(at: point, in: regions)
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
        if let index = region(at: point) { perform(DiskMapAction(generation: generation, item: regions[index].part.hoverItem), keyboard: false) }
        else if let configuration, configuration.mode == .sunburst, configuration.canGoUp,
                hypot(point.x - bounds.midX, point.y - bounds.midY) < max(1, min(bounds.width, bounds.height) / 2 - 18) * 0.34 {
            goUp(generation: generation, keyboard: false)
        }
    }
    func perform(_ action: DiskMapAction, keyboard: Bool) {
        guard let part = currentPart(action) else { return }
        if part.node.kind == 0 {
            keyboardNavigation = keyboard ? .init(destination: part.path) : nil
            open(part.path)
        } else if part.node.kind < 3 { inspect(part.path) }
        else if part.node.isMapSummary { showContents?(part.owningFolder) }
    }
    func goUp(generation token: UUID, keyboard: Bool) {
        guard readyForInteraction, generation == token, let configuration, configuration.canGoUp,
              let parent = FolderBreadcrumb.parent(path: configuration.base, root: "/") else { return }
        keyboardNavigation = keyboard ? .init(destination: parent, returnBranch: configuration.base) : nil
        open(parent)
    }
    private func currentPart(_ action: DiskMapAction) -> DiskChartPart? {
        guard readyForInteraction, action.generation == generation, let index = hoverIndices[action.item] else { return nil }
        return regions[index].part
    }

    func contextMenu(_ event: NSEvent) -> NSMenu? {
        guard let index = region(at: convert(event.locationInWindow, from: nil)) else { return nil }
        let part = regions[index].part
        let menu = NSMenu()
        let target = DiskMapAction(generation: generation, item: part.hoverItem)
        func addItem(_ title: String, action: Selector, command: Any) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = command
            menu.addItem(item)
        }
        if part.node.isMapSummary {
            guard showContents != nil else { return nil }
            addItem("Browse folder contents", action: #selector(showSummary(_:)), command: target)
        } else if part.node.kind < 3 {
            let include = !cleanupSelection.wrappedValue.contains(part.path)
            addItem("Details", action: #selector(showDetails(_:)), command: target)
            if locateContents != nil {
                let label = part.depth == 1 ? "Show in Contents" : "Show Branch in Contents"
                addItem(label, action: #selector(showContentsRow(_:)), command: target)
            }
            if include, let protection = part.node.cleanupProtection {
                menu.addItem(NSMenuItem(title: protection.title, action: nil, keyEquivalent: ""))
            } else if !include || allowsLiveFileActions() {
                addItem(include ? "Add to cleanup" : "Remove from cleanup", action: #selector(changeCleanup(_:)),
                        command: CleanupCommand(target: target, include: include))
            }
            if allowsLiveFileActions() { addItem("Show in Finder", action: #selector(revealItem(_:)), command: target) }
        }
        return menu.items.isEmpty ? nil : menu
    }
    @objc private func showSummary(_ item: NSMenuItem) {
        if let action = item.representedObject as? DiskMapAction { perform(action, keyboard: false) }
    }
    @objc private func showDetails(_ item: NSMenuItem) {
        if let action = item.representedObject as? DiskMapAction, let part = currentPart(action), part.node.kind < 3 { inspect(part.path) }
    }
    @objc private func showContentsRow(_ item: NSMenuItem) {
        if let action = item.representedObject as? DiskMapAction { locateContentsRow(action) }
    }
    func locateContentsRow(_ action: DiskMapAction) {
        guard currentPart(action) != nil, let index = hoverIndices[action.item], let locateContents else { return }
        let ancestor = regions[hierarchy.topLevelAncestor(of: index)].part
        guard ancestor.node.kind < 3 else { return }
        locateContents(ancestor.hoverItem)
    }
    @objc private func changeCleanup(_ item: NSMenuItem) {
        guard let command = item.representedObject as? CleanupCommand, let part = currentPart(command.target),
              part.node.kind < 3 else { return }
        setCleanupIncluded(command.include, part: part)
    }
    private func setCleanupIncluded(_ include: Bool, part: DiskChartPart) {
        guard !include || (part.node.cleanupProtection == nil && allowsLiveFileActions()) else { return }
        let path = part.path
        var selection = cleanupSelection.wrappedValue
        guard include != selection.contains(path) else { return }
        if include { selection.insert(path) } else { selection.remove(path) }
        cleanupSelection.wrappedValue = selection
    }
    @objc private func revealItem(_ item: NSMenuItem) {
        if allowsLiveFileActions(), let action = item.representedObject as? DiskMapAction,
           let part = currentPart(action), part.node.kind < 3 { reveal(part.path) }
    }
    func handleKey(_ event: NSEvent) -> Bool {
        if !isInteractive, event.keyCode == 53, let dismissCoveredDetails {
            dismissCoveredDetails()
            return true
        }
        guard readyForInteraction else { return false }
        if event.keyCode == 126, event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            goUp(generation: generation, keyboard: true); return true
        }
        switch event.keyCode {
        case 123, 126: highlight(max(0, (hovered ?? 1) - 1), animated: false, controlsCursor: false)
        case 124, 125: if !regions.isEmpty { highlight(min(regions.count - 1, (hovered ?? -1) + 1), animated: false, controlsCursor: false) }
        case 36:
            if let hovered {
                let action = DiskMapAction(generation: generation, item: regions[hovered].part.hoverItem)
                if locateContents != nil, event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .shift {
                    locateContentsRow(action)
                } else { perform(action, keyboard: true) }
            }
        case 49:
            guard event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
                  let hovered, regions.indices.contains(hovered), regions[hovered].part.node.kind < 3 else { return false }
            if !event.isARepeat {
                let part = regions[hovered].part
                setCleanupIncluded(!cleanupSelection.wrappedValue.contains(part.path), part: part)
            }
        case 53: if let escape { escape() } else { highlight(nil, animated: false) }
        default: return false
        }
        return true
    }
}
