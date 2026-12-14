import AppKit

@MainActor
final class OverviewMapNSView: NSView {
    let map = DiskMapNSView()
    let hoverState = DiskMapHoverState()
    private let heading = NSTextField(labelWithString: "Largest items")
    private let amount = NSTextField(labelWithString: "")
    private let fraction = NSTextField(labelWithString: "")
    private(set) var rows: [OverviewMapItemButton] = []
    private var configuration: DiskMapConfiguration?
    private(set) var isDetached = false
    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        addSubview(map); addSubview(heading)
        addSubview(amount); addSubview(fraction)
        amount.font = .monospacedDigitSystemFont(ofSize: 26, weight: .medium)
        fraction.font = .systemFont(ofSize: 13)
        fraction.textColor = .secondaryLabelColor
        heading.font = .systemFont(ofSize: 13, weight: .medium)
        heading.textColor = .secondaryLabelColor
        setAccessibilityRole(.group)
        setAccessibilityLabel("Storage map and largest items")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ value: DiskMapConfiguration, enabled: Bool) {
        guard !isDetached else { return }
        let changed = configuration?.layoutKey != value.layoutKey
        configuration = value
        hoverState.configure(root: value.root, base: value.base)
        map.setInteractive(enabled)
        if changed {
            for row in rows { row.detach(); row.removeFromSuperview() }
            let parts = OverviewFlow.largest(value)
            let bytes = parts.reduce(UInt64(0)) { sum, part in
                let result = sum.addingReportingOverflow(part.node.alloc)
                return result.overflow ? UInt64.max : result.partialValue
            }
            let share = parts.reduce(0.0) { $0 + ($1.end - $1.start) / (2 * .pi) }
            amount.stringValue = DiskFormat.bytes(bytes)
            fraction.stringValue = share.formatted(.percent.precision(.fractionLength(0...1))) + " of scan · " + (parts.count == 1 ? "Largest item" : "Top \(parts.count)")
            rows = parts.map { part in
                let row = OverviewMapItemButton(part: part)
                row.activate = { [weak self] in self?.activate(part) }
                addSubview(row)
                return row
            }
        }
        updateMap()
        let context = hoverState.contextID(root: value.root, base: value.base)
        for row in rows { row.connect(state: hoverState, context: context, enabled: enabled) }
        needsLayout = true
    }

    private var showList: Bool {
        bounds.width >= 580 && OverviewFlow.listTop(height: bounds.height, count: rows.count) >= 0 && !rows.isEmpty
    }

    private func updateMap() {
        guard var value = configuration else { return }
        if value.overviewStyle == .flow && !showList { value.overviewStyle = .rings }
        map.configure(value)
        map.connectHover(hoverState)
    }

    override func layout() {
        super.layout()
        if configuration?.overviewStyle == .flow, (map.configuration?.overviewStyle == .flow) != showList { updateMap() }
        let flow = map.configuration?.overviewStyle == .flow
        amount.isHidden = !flow
        fraction.isHidden = !flow
        heading.isHidden = !showList
        for row in rows {
            if !showList, !row.isHidden {
                row.endHover()
                if window?.firstResponder === row { window?.makeFirstResponder(map) }
            }
            row.isHidden = !showList
        }
        let listWidth = showList ? min(240, max(200, bounds.width * 0.32)) : 0
        let gap: CGFloat = showList ? (flow ? 6 : 20) : 0
        map.frame = NSRect(x: 0, y: 0, width: max(0, bounds.width - listWidth - gap), height: bounds.height)
        guard showList else { return }
        let x = bounds.width - listWidth
        let top = OverviewFlow.listTop(height: bounds.height, count: rows.count, flow: flow)
        let step = OverviewFlow.step(height: bounds.height, count: rows.count, flow: flow)
        amount.frame = NSRect(x: 8, y: 15, width: map.bounds.width * 0.56, height: 34)
        fraction.frame = NSRect(x: 8, y: 51, width: map.bounds.width * 0.56, height: 20)
        heading.frame = NSRect(x: x + 10, y: top, width: listWidth - 20, height: 20)
        for (index, row) in rows.enumerated() {
            row.frame = NSRect(x: x, y: top + OverviewFlow.header + (CGFloat(index) + 0.5) * step - 29, width: listWidth, height: 58)
        }
    }

    private func activate(_ part: DiskChartPart) {
        guard !isDetached, map.isInteractive, rows.contains(where: { $0.part.hoverItem == part.hoverItem }) else { return }
        if part.node.kind == 0 { map.open(part.path) }
        else if part.node.kind < 3 { map.inspect(part.path) }
        else if part.node.isMapSummary { map.showContents?(part.owningFolder) }
    }

    func detach() {
        guard !isDetached else { return }
        isDetached = true
        for row in rows { row.detach() }
        map.detach(); hoverState.configure(root: nil, base: ""); configuration = nil
    }
}
