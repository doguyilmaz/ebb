import AppKit

@MainActor
final class DiskMapCaptionView: NSView, DiskMapHoverReceiver {
    let title = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")
    let value = NSTextField(labelWithString: "")
    private let owner = UUID()
    private var binding: DiskMapHoverBinding?
    private var configuration: DiskMapConfiguration?
    private var admittedContext: UUID?
    private(set) var isDetached = false
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for field in [title, detail, value] {
            field.maximumNumberOfLines = 1; field.lineBreakMode = .byTruncatingMiddle
            addSubview(field)
        }
        title.font = .systemFont(ofSize: 13, weight: .medium)
        detail.font = .systemFont(ofSize: 12); detail.textColor = .secondaryLabelColor
        value.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium); value.alignment = .right
        setAccessibilityElement(true); setAccessibilityRole(.staticText); setAccessibilityChildren([])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ configuration: DiskMapConfiguration, state: DiskMapHoverState, enabled: Bool) {
        guard !isDetached else { return }
        let context = state.contextID(root: configuration.root, base: configuration.base)
        if binding?.state !== state || admittedContext != context || !enabled { disconnect() }
        self.configuration = configuration; admittedContext = context
        if enabled, binding == nil, let context,
           let lease = state.register(owner: owner, context: context, source: .caption, receiver: self) {
            binding = DiskMapHoverBinding(state: state, lease: lease)
        }
        receiveHover(enabled && binding != nil ? state.current : nil)
    }

    func receiveHover(_ focus: DiskMapHoverFocus?) {
        guard !isDetached, let configuration else { clear(); return }
        guard let focus, focus.lease.context == admittedContext else {
            title.stringValue = "Explore this folder"
            detail.stringValue = configuration.age ? "Stronger teal means older. Gray means no date." : "Point to an area to see its name and size."
            value.stringValue = ""; toolTip = nil
            setAccessibilityLabel(title.stringValue + ". " + detail.stringValue)
            needsLayout = true; return
        }
        let bytes = configuration.unique ? focus.node.unique : focus.node.alloc
        let base = configuration.base.hasSuffix("/") ? configuration.base : configuration.base + "/"
        let parent = (focus.item.path as NSString).deletingLastPathComponent
        let relative = parent != base && parent.hasPrefix(base)
            ? String(parent.dropFirst(base.count)).replacingOccurrences(of: "/", with: " › ")
            : DiskFormat.locationName(configuration.base)
        title.stringValue = focus.node.mapTitle
        if bytes == 0 {
            detail.stringValue = relative + (configuration.unique ? " · No unique space to draw" : " · No on-disk space to draw")
        } else if configuration.age {
            let date = focus.node.modified.map { DiskFormat.fileDate($0, now: Date(timeIntervalSince1970: configuration.now)) } ?? "—"
            detail.stringValue = date == "—" ? "No change date recorded" : "Last changed " + date
        } else if focus.node.isMapSummary {
            detail.stringValue = relative + " · Browse contents for individual files"
        } else {
            let total = configuration.unique ? configuration.root.unique : configuration.root.alloc
            let fraction = (Double(bytes) / Double(max(1, total))).formatted(.percent.precision(.fractionLength(0...1)))
            detail.stringValue = relative + " · " + fraction + " of this folder"
        }
        value.stringValue = DiskFormat.bytes(bytes)
        toolTip = focus.node.isMapSummary ? parent : focus.item.path
        setAccessibilityLabel(title.stringValue + ", " + value.stringValue + ". " + detail.stringValue)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let width = max(0, bounds.width)
        let valueWidth = value.stringValue.isEmpty ? 0 : min(width * 0.35, max(64, value.singleLineWidth()))
        title.frame = CGRect(x: 0, y: 0, width: max(0, width - valueWidth - (valueWidth > 0 ? 12 : 0)), height: 18)
        value.frame = CGRect(x: width - valueWidth, y: 0, width: valueWidth, height: 18)
        detail.frame = CGRect(x: 0, y: 20, width: width, height: 16)
    }
    private func disconnect() {
        let previous = binding; binding = nil
        if let previous { previous.state.unregister(previous.lease) }
    }
    private func clear() {
        for field in [title, detail, value] { field.stringValue = "" }
        toolTip = nil; setAccessibilityLabel("")
    }
    func detach() {
        guard !isDetached else { return }
        isDetached = true; disconnect(); configuration = nil; admittedContext = nil; clear()
    }
}
