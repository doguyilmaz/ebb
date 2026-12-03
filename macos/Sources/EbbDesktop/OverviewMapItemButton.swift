import AppKit

@MainActor
final class OverviewMapItemButton: NSButton, DiskMapHoverReceiver {
    let part: DiskChartPart
    let share: Double
    var activate: () -> Void = {}
    private let sizeText: String
    private let shareText: String
    private let actionSymbol: NSImage?
    private let owner = UUID()
    private var binding: DiskMapHoverBinding?
    private var tracking: NSTrackingArea?
    private var pointerInside = false
    private(set) var linkedHighlight = false
    private(set) var isDetached = false
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { isEnabled && !isDetached && !isHidden }

    init(part: DiskChartPart) {
        self.part = part
        share = min(1, max(0, (part.end - part.start) / (2 * .pi)))
        sizeText = DiskFormat.bytes(part.node.alloc)
        let format = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(0))
        shareText = share > 0 && share < 0.01 ? "<" + 0.01.formatted(format) : share.formatted(format)
        let inspectsFile = !part.node.isMapSummary && part.node.kind != 0
        let symbol = NSImage(systemSymbolName: inspectsFile ? "info.circle" : "chevron.right", accessibilityDescription: nil)
        let symbolStyle = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
            .applying(.init(paletteColors: [.secondaryLabelColor]))
        actionSymbol = symbol?.withSymbolConfiguration(symbolStyle)
        super.init(frame: .zero)
        title = ""; isBordered = false; focusRingType = .none
        setButtonType(.momentaryPushIn); target = self; action = #selector(performActivation)
        toolTip = part.node.isMapSummary ? "Chart summary · browse folder contents" : part.path
        setAccessibilityLabel("\(part.node.mapTitle), \(sizeText), \(shareText) of the map")
        setAccessibilityHelp(part.node.isMapSummary ? "Browse the containing folder" : part.node.kind == 0 ? "Open folder" : "Inspect file")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func connect(state: DiskMapHoverState, context: UUID?, enabled: Bool) {
        guard !isDetached else { return }
        updateEnabled(enabled)
        if binding?.state !== state || binding?.lease.context != context || !enabled { disconnect() }
        if enabled, binding == nil, let context,
           let lease = state.register(owner: owner, context: context, source: .row, receiver: self) {
            binding = DiskMapHoverBinding(state: state, lease: lease)
        }
        needsDisplay = true
    }
    func receiveHover(_ focus: DiskMapHoverFocus?) {
        let matches = focus.map { $0.item == part.hoverItem || part.node.kind == 0 && $0.item.path.utf8.starts(with: (part.path + "/").utf8) } ?? false
        if linkedHighlight != matches { linkedHighlight = matches; needsDisplay = true }
    }
    func beginHover() {
        guard !isDetached, isEnabled, !isHidden else { return }
        pointerInside = true
        linkToMap()
    }
    private func linkToMap() {
        guard !isDetached, isEnabled, !isHidden, let binding else { return }
        binding.state.focus(part.hoverItem, from: binding.lease)
    }
    func endHover() {
        pointerInside = false
        if let binding { binding.state.clear(from: binding.lease) }
    }
    @objc private func performActivation() { if !isDetached, isEnabled, !isHidden { activate() } }

    override func draw(_ dirtyRect: NSRect) {
        let color = part.node.isMapSummary ? NSColor.secondaryLabelColor : EbbTheme.nativePalette[part.colorIndex % EbbTheme.nativePalette.count]
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        if isEnabled && (linkedHighlight || isHighlighted) { color.withAlphaComponent(isHighlighted ? 0.16 : 0.09).setFill(); shape.fill() }
        if window?.firstResponder === self { EbbTheme.nativeTide.setStroke(); shape.lineWidth = 1; shape.stroke() }
        let marker = NSRect(x: 10, y: 13, width: 8, height: 8)
        color.setFill(); NSBezierPath(ovalIn: marker).fill()
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingMiddle
        let ink: NSColor = isEnabled ? .labelColor : .disabledControlTextColor
        let textWidth = max(0, bounds.width - 60)
        (part.node.mapTitle as NSString).draw(in: NSRect(x: 28, y: 8, width: textWidth, height: 20), withAttributes: [.font: NSFont.systemFont(ofSize: 14, weight: .medium), .foregroundColor: ink, .paragraphStyle: paragraph])
        let caption: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular), .foregroundColor: NSColor.secondaryLabelColor]
        let shareWidth = (shareText as NSString).size(withAttributes: caption).width.rounded(.up)
        let detail = sizeText + (part.node.isMapSummary ? " · grouped" : "")
        (detail as NSString).draw(in: NSRect(x: 28, y: 29, width: max(0, textWidth - shareWidth - 7), height: 16), withAttributes: caption)
        (shareText as NSString).draw(at: NSPoint(x: 28 + textWidth - shareWidth, y: 29), withAttributes: caption)
        let track = NSRect(x: 28, y: 47, width: textWidth, height: 2)
        EbbTheme.nativeLine.setFill()
        NSBezierPath(roundedRect: track, xRadius: 1, yRadius: 1).fill()
        color.setFill()
        NSBezierPath(roundedRect: NSRect(origin: track.origin, size: NSSize(width: track.width * share, height: track.height)), xRadius: 1, yRadius: 1).fill()
        if let actionSymbol {
            actionSymbol.draw(in: NSRect(x: bounds.width - 24, y: 19, width: 14, height: 14),
                from: .zero, operation: .sourceOver, fraction: isEnabled ? 1 : 0.45, respectFlipped: true, hints: nil)
        }
    }
    override func becomeFirstResponder() -> Bool {
        guard super.becomeFirstResponder() else { return false }
        linkToMap()
        needsDisplay = true
        return true
    }
    override func resignFirstResponder() -> Bool {
        guard super.resignFirstResponder() else { return false }
        if !pointerInside { endHover() }
        needsDisplay = true
        return true
    }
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
    override func mouseExited(with event: NSEvent) {
        pointerInside = false
        if window?.firstResponder !== self { endHover() }
    }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    private func disconnect() {
        let old = binding; binding = nil; linkedHighlight = false
        pointerInside = false
        if let old { old.state.unregister(old.lease) }
    }

    private func updateEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        if !enabled, let window, window.firstResponder === self {
            // AppKit's implicit search for the next key view would reenter
            // the hosting view while SwiftUI is still laying it out.
            window.makeFirstResponder(nil)
        }
        isEnabled = enabled
    }

    func detach() {
        guard !isDetached else { return }
        isDetached = true
        disconnect()
        activate = {}
        target = nil
        action = nil
        updateEnabled(false)
        if let tracking { removeTrackingArea(tracking) }; tracking = nil
    }
}
