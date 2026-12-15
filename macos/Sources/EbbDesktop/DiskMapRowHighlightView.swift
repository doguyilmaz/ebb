import AppKit

@MainActor
final class DiskMapRowHighlightView: NSView, DiskMapHoverReceiver {
    private let owner = UUID()
    private var binding: DiskMapHoverBinding?
    private var item: DiskMapHoverItem?
    private var admittedContext: UUID?
    private var tracking: NSTrackingArea?
    private var localHover = false
    private var keyboardFocused = false
    private var selected = false
    private var color = NSColor.secondaryLabelColor
    private var enabled = true
    private(set) var linkedHighlight = false
    private(set) var isDetached = false
    var representedItem: DiskMapHoverItem? { item }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func configure(item: DiskMapHoverItem, state: DiskMapHoverState, context: UUID?, selected: Bool, color: NSColor,
                   enabled: Bool, keyboardFocused: Bool = false) {
        guard !isDetached else { return }
        self.selected = selected; self.color = color; self.enabled = enabled
        let changed = self.item != item || admittedContext != context || binding?.state !== state
        if changed || !enabled { disconnect(); localHover = false }
        self.item = item; admittedContext = context
        let needsBinding = binding == nil
        if enabled, binding == nil, let context, let lease = state.register(owner: owner, context: context, source: .row, receiver: self) {
            binding = DiskMapHoverBinding(state: state, lease: lease)
        }
        updateKeyboardFocus(keyboardFocused, newBinding: needsBinding)
        needsDisplay = true
    }
    func setKeyboardFocused(_ focused: Bool) { updateKeyboardFocus(focused, newBinding: false) }

    private func updateKeyboardFocus(_ focused: Bool, newBinding: Bool) {
        let changed = keyboardFocused != focused
        keyboardFocused = focused
        guard changed || newBinding else { return }
        needsDisplay = true
        guard let binding, let item else { return }
        let state = binding.state
        if focused {
            state.focusFromKeyboard(item, from: binding.lease)
        } else {
            if localHover, state.current?.lease == binding.lease, state.current?.fromKeyboard == true {
                state.focus(item, from: binding.lease)
            }
            state.clearKeyboardFocus(from: binding.lease)
        }
    }
    func receiveHover(_ focus: DiskMapHoverFocus?) {
        let matches: Bool
        if let focus, let item, focus.lease.context == admittedContext {
            matches = item == focus.item || item.kind == 0 && focus.item.path.utf8.starts(with: (item.path + "/").utf8)
        } else { matches = false }
        if linkedHighlight != matches { linkedHighlight = matches; needsDisplay = true }
    }
    func beginHover() {
        guard !isDetached, enabled else { return }
        if !localHover { localHover = true; needsDisplay = true }
        if let binding, let item { binding.state.focus(item, from: binding.lease) }
    }
    func endHover() {
        if localHover { localHover = false; needsDisplay = true }
        if let binding { binding.state.clear(from: binding.lease) }
    }
    override func draw(_ dirtyRect: NSRect) {
        let active = enabled && (linkedHighlight || localHover || keyboardFocused)
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5), shape = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
        if selected { NSColor(EbbTheme.tide).withAlphaComponent(0.08).setFill(); shape.fill() }
        else if active {
            if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
                NSColor.controlBackgroundColor.setFill()
                shape.fill()
            } else {
                NSGradient(starting: color.withAlphaComponent(0.17), ending: color.withAlphaComponent(0.035))?
                    .draw(in: shape, angle: 0)
            }
        }
        if selected || active {
            let edge = NSRect(x: rect.minX + 1, y: rect.midY - 10, width: 2.5, height: 20)
            (selected ? NSColor(EbbTheme.tide) : color).setFill()
            NSBezierPath(roundedRect: edge, xRadius: 1.25, yRadius: 1.25).fill()
        }
        if active {
            (keyboardFocused ? NSColor(EbbTheme.tide) : color.withAlphaComponent(0.35)).setStroke()
            shape.lineWidth = 1; shape.stroke()
        }
    }
    override func updateTrackingAreas() {
        if let tracking { removeTrackingArea(tracking) }; tracking = nil
        if !isDetached {
            let area = NSTrackingArea(rect: .zero, options: [.activeInKeyWindow, .inVisibleRect, .mouseEnteredAndExited, .mouseMoved], owner: self)
            addTrackingArea(area); tracking = area
        }
        super.updateTrackingAreas()
    }
    override func mouseEntered(with event: NSEvent) { beginHover() }
    override func mouseMoved(with event: NSEvent) { beginHover() }
    override func mouseExited(with event: NSEvent) { endHover() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    private func disconnect() {
        let previous = binding; binding = nil; linkedHighlight = false
        if let previous { previous.state.unregister(previous.lease) }
    }

    func clearItem() {
        disconnect()
        item = nil
        admittedContext = nil
        localHover = false
        keyboardFocused = false
        selected = false
        enabled = false
        needsDisplay = true
    }

    func detach() {
        guard !isDetached else { return }
        isDetached = true; clearItem()
        if let tracking { removeTrackingArea(tracking) }; tracking = nil
    }
}
