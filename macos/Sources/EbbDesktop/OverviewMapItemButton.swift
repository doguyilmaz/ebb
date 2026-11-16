import AppKit

@MainActor
final class OverviewMapItemButton: NSButton, DiskMapHoverReceiver {
    let part: DiskChartPart
    var activate: () -> Void = {}
    private let owner = UUID()
    private var binding: DiskMapHoverBinding?
    private var tracking: NSTrackingArea?
    private(set) var linkedHighlight = false
    private(set) var isDetached = false
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { isEnabled && !isDetached && !isHidden }

    init(part: DiskChartPart) {
        self.part = part
        super.init(frame: .zero)
        title = ""; isBordered = false; focusRingType = .none
        setButtonType(.momentaryPushIn); target = self; action = #selector(performActivation)
        toolTip = part.node.isMapSummary ? "Chart summary · browse folder contents" : part.path
        setAccessibilityLabel("\(part.node.mapTitle), \(DiskFormat.bytes(part.node.alloc))")
        setAccessibilityHelp(part.node.isMapSummary ? "Browse the containing folder" : part.node.kind == 0 ? "Open folder" : "Inspect file")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func connect(state: DiskMapHoverState, context: UUID?, enabled: Bool) {
        guard !isDetached else { return }
        isEnabled = enabled
        if binding?.state !== state || binding?.lease.context != context || !enabled { disconnect() }
        if enabled, binding == nil, let context,
           let lease = state.register(owner: owner, context: context, source: .row, receiver: self) {
            binding = DiskMapHoverBinding(state: state, lease: lease)
        }
        needsDisplay = true
    }
    func receiveHover(_ focus: DiskMapHoverFocus?) {
        let matches = focus.map { $0.part.hoverItem == part.hoverItem || part.node.kind == 0 && $0.part.path.hasPrefix(part.path + "/") } ?? false
        if linkedHighlight != matches { linkedHighlight = matches; needsDisplay = true }
    }
    func beginHover() {
        guard !isDetached, isEnabled, !isHidden, let binding else { return }
        binding.state.focus(part.hoverItem, from: binding.lease)
    }
    func endHover() { if let binding { binding.state.clear(from: binding.lease) } }
    @objc private func performActivation() { if !isDetached, isEnabled, !isHidden { activate() } }

    override func draw(_ dirtyRect: NSRect) {
        let color = part.node.isMapSummary ? NSColor(EbbTheme.muted) : EbbTheme.nativePalette[part.colorIndex % EbbTheme.nativePalette.count]
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        if isEnabled && (linkedHighlight || isHighlighted) { color.withAlphaComponent(isHighlighted ? 0.16 : 0.09).setFill(); shape.fill() }
        if window?.firstResponder === self { color.withAlphaComponent(0.65).setStroke(); shape.lineWidth = 1; shape.stroke() }
        color.setFill(); NSBezierPath(ovalIn: NSRect(x: 10, y: 14, width: 8, height: 8)).fill()
        let paragraph = NSMutableParagraphStyle(); paragraph.lineBreakMode = .byTruncatingMiddle
        let ink: NSColor = isEnabled ? .labelColor : .disabledControlTextColor
        (part.node.mapTitle as NSString).draw(in: NSRect(x: 28, y: 7, width: bounds.width - 42, height: 20), withAttributes: [.font: NSFont.systemFont(ofSize: 14, weight: .medium), .foregroundColor: ink, .paragraphStyle: paragraph])
        let detail = DiskFormat.bytes(part.node.alloc) + (part.node.isMapSummary ? " · grouped" : "")
        (detail as NSString).draw(in: NSRect(x: 28, y: 30, width: bounds.width - 42, height: 18), withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: paragraph])
    }
    override func becomeFirstResponder() -> Bool { let result = super.becomeFirstResponder(); needsDisplay = true; return result }
    override func resignFirstResponder() -> Bool { let result = super.resignFirstResponder(); needsDisplay = true; return result }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 { performActivation() } else { super.keyDown(with: event) }
    }
    override func updateTrackingAreas() {
        if let tracking { removeTrackingArea(tracking) }; tracking = nil
        if !isDetached {
            let area = NSTrackingArea(rect: .zero, options: [.activeInKeyWindow, .inVisibleRect, .mouseEnteredAndExited], owner: self)
            addTrackingArea(area); tracking = area
        }
        super.updateTrackingAreas()
    }
    override func mouseEntered(with event: NSEvent) { beginHover() }
    override func mouseExited(with event: NSEvent) { endHover() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    private func disconnect() {
        let old = binding; binding = nil; linkedHighlight = false
        if let old { old.state.unregister(old.lease) }
    }
    func detach() {
        guard !isDetached else { return }
        isDetached = true; disconnect(); activate = {}; target = nil; action = nil; isEnabled = false
        if let tracking { removeTrackingArea(tracking) }; tracking = nil
    }
}
