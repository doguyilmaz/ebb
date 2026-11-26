import Foundation

extension DiskMapNSView: DiskMapHoverReceiver {
    func connectHover(_ state: DiskMapHoverState?) {
        guard !isDetached, isInteractive, let state, let configuration,
              let context = state.contextID(root: configuration.root, base: configuration.base) else { disconnectHover(); return }
        if let current = hoverBinding, current.state === state, current.lease.context == context { return }
        disconnectHover()
        if let lease = state.register(owner: hoverOwner, context: context, source: .chart, receiver: self) {
            hoverBinding = DiskMapHoverBinding(state: state, lease: lease)
            applyLinkedHover()
        }
    }
    func disconnectHover() {
        let previous = hoverBinding; hoverBinding = nil; linkedFocus = nil
        if let previous { previous.state.unregister(previous.lease) }
    }
    func receiveHover(_ focus: DiskMapHoverFocus?) {
        let animated = focus?.fromKeyboard != true && linkedFocus?.fromKeyboard != true
        linkedFocus = focus
        applyLinkedHover(animated: animated)
    }
    func applyLinkedHover(animated: Bool = true) {
        guard readyForInteraction, hoverBinding != nil else { return }
        let item = linkedFocus?.part.hoverItem
        let index = item.flatMap { hoverIndices[$0] }
        if hovered != index {
            highlight(index, animated: animated && linkedFocus?.fromKeyboard != true, broadcast: false, controlsCursor: false)
        }
    }
    func updateCenterReadout() {
        guard let configuration, !isDetached else { centerReadout.clear(); return }
        centerReadout.update(configuration: configuration, size: bounds.size, part: hovered.flatMap { regions.indices.contains($0) ? regions[$0].part : nil })
    }
}
