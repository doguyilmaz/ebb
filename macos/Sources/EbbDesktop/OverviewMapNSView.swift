import AppKit

@MainActor
final class OverviewMapNSView: NSView {
    let map = DiskMapNSView()
    let hoverState = DiskMapHoverState()
    private let heading = NSTextField(labelWithString: "Largest items")
    private(set) var rows: [OverviewMapItemButton] = []
    private var configuration: DiskMapConfiguration?
    private(set) var isDetached = false
    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        addSubview(map); addSubview(heading)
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
        map.setInteractive(enabled); map.configure(value); map.connectHover(hoverState)
        if changed {
            for row in rows { row.detach(); row.removeFromSuperview() }
            // Keep the map's original palette slots when ranking by size. Synthetic
            // aggregates remain aggregates; they can only open the parent listing.
            let parts = SunburstLayout.parts(root: value.root, base: value.base, unique: false)
                .filter { $0.depth == 1 }
                .enumerated().sorted {
                    $0.element.node.alloc == $1.element.node.alloc ? $0.offset < $1.offset : $0.element.node.alloc > $1.element.node.alloc
                }.prefix(5).map(\.element)
            rows = parts.map { part in
                let row = OverviewMapItemButton(part: part)
                row.activate = { [weak self] in self?.activate(part) }
                addSubview(row)
                return row
            }
        }
        let context = hoverState.contextID(root: value.root, base: value.base)
        for row in rows { row.connect(state: hoverState, context: context, enabled: enabled) }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        // The minimum supported window leaves enough room for the original map
        // diameter plus a legible list. Smaller transient sizes keep the map usable.
        let showList = bounds.width >= 580 && !rows.isEmpty
        heading.isHidden = !showList
        for row in rows {
            if !showList, !row.isHidden {
                row.endHover()
                if window?.firstResponder === row { window?.makeFirstResponder(map) }
            }
            row.isHidden = !showList
        }
        let listWidth = showList ? min(240, max(200, bounds.width * 0.32)) : 0
        let gap: CGFloat = showList ? 20 : 0
        map.frame = NSRect(x: 0, y: 0, width: max(0, bounds.width - listWidth - gap), height: bounds.height)
        guard showList else { return }
        let x = bounds.width - listWidth
        let top = max(0, (bounds.height - CGFloat(rows.count) * 62 - 30) / 2)
        heading.frame = NSRect(x: x + 10, y: top, width: listWidth - 20, height: 20)
        for (index, row) in rows.enumerated() {
            row.frame = NSRect(x: x, y: top + 30 + CGFloat(index) * 62, width: listWidth, height: 58)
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
