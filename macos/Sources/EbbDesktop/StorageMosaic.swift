import EbbCore
import SwiftUI

struct StorageMosaic: Equatable {
    enum Kind: Equatable { case used, free, item(Int), remainder }
    struct Band: Equatable {
        let kind: Kind
        let title: String
        let bytes: UInt64
    }

    let total: UInt64
    let bands: [Band]

    init(capacity: UInt64, used: UInt64, free: UInt64) {
        guard capacity > 0, free <= capacity, used == capacity - free else {
            total = 0
            bands = []
            return
        }
        total = capacity
        bands = [Band(kind: .used, title: "Used", bytes: used), Band(kind: .free, title: "Free", bytes: free)]
    }

    // Folder allocations describe one saved scan. Never subtract them from live free space.
    init?(snapshot: Meta, slice: DiskSlice?) {
        guard let slice, FilePathKey.matches(slice.path, snapshot.root), let root = slice.root,
              root.alloc == snapshot.scanned, root.alloc > 0, let children = root.children else { return nil }
        var remaining = root.alloc
        var largest: [(slot: Int, node: DiskNode)] = []
        for (slot, child) in children.enumerated() {
            guard child.alloc <= remaining else { return nil }
            remaining -= child.alloc
            guard child.alloc > 0, !child.isMapSummary else { continue }
            let rank = largest.firstIndex { $0.node.alloc < child.alloc } ?? largest.count
            if rank < 5 {
                largest.insert((slot, child), at: rank)
                if largest.count > 5 { largest.removeLast() }
            }
        }
        guard !largest.isEmpty else { return nil }
        total = root.alloc
        var result = largest.map { Band(kind: .item($0.slot), title: $0.node.mapTitle, bytes: $0.node.alloc) }
        let other = largest.reduce(root.alloc) { $0 - $1.node.alloc }
        if other > 0 { result.append(Band(kind: .remainder, title: "Other items", bytes: other)) }
        bands = result
    }

    // A band can start or end partway down a column. Keep pointer targets
    // on the same cells as the drawing, including single-cell bands.
    static func hitRects(_ cells: Range<Int>, rows: Int, columns: Int, size: CGSize) -> [CGRect] {
        guard !cells.isEmpty, rows > 0, columns > 0 else { return [] }
        let dx = size.width / CGFloat(columns), dy = size.height / CGFloat(rows)
        var start = cells.lowerBound
        var rects: [CGRect] = []
        while start < cells.upperBound {
            let row = start % rows
            let left = cells.upperBound - start
            let width = row == 0 ? max(1, left / rows) : 1
            let height = min(rows - row, left)
            rects.append(CGRect(x: CGFloat(start / rows) * dx, y: CGFloat(row) * dy,
                                width: CGFloat(width) * dx, height: CGFloat(height) * dy))
            start += width * height
        }
        return rects
    }

    func ranges(count: Int) -> [Range<Int>] {
        guard total > 0, count > 0 else { return [] }
        var cumulative: UInt64 = 0
        var start = 0
        return bands.map { band in
            cumulative += band.bytes
            let end = Int((Double(cumulative) / Double(total) * Double(count)).rounded())
            defer { start = end }
            return start..<end
        }
    }
}

extension StorageMosaic.Kind {
    @MainActor var color: Color {
        switch self {
        case .item(let slot): EbbTheme.palette[slot % EbbTheme.palette.count]
        case .remainder: EbbTheme.secondary
        case .used: EbbTheme.tide
        case .free: EbbTheme.line
        }
    }
}

/// Draw the whole field in one pass. Brightness forms a wave, area encodes bytes.
struct StorageMosaicField: View {
    let mosaic: StorageMosaic
    var scan: LiveScanState?
    var detailed = false
    var highlight: Int?
    var hover: ((Int?) -> Void)?
    var select: ((Int) -> Void)?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    struct Grid: Equatable {
        let size: CGSize
        let rows: Int
        let columns: Int
        var dx: CGFloat { size.width / CGFloat(columns) }
        var dy: CGFloat { size.height / CGFloat(rows) }

        func cell(_ index: Int, free: Bool) -> CGRect {
            let width = min(dx, dy) * (free ? 0.58 : 0.80)
            return CGRect(x: (CGFloat(index / rows) + 0.5) * dx - width / 2,
                          y: (CGFloat(index % rows) + 0.5) * dy - width / 2, width: width, height: width)
        }
    }

    private static func brightness(column: Int, row: Int, rows: Int) -> Int {
        let phase = Double(column) * 0.115
        let wave = 0.5 + 0.28 * sin(phase) + 0.13 * sin(phase * 1.85 + 1.4)
        let distance = abs((Double(row) + 0.5) / Double(rows) - wave)
        let seed = column * 83 + row * 47 + column * row * 7
        let glint = Double(seed % 37) / 37.0
        return min(5, Int(3.3 * max(0, 1 - distance * 3.8) + 3 * glint))
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let rows = detailed ? 12 : 7
            let columns = max(1, min(220, Int((size.width * CGFloat(rows) / max(1, size.height)).rounded())))
            let ranges = mosaic.ranges(count: rows * columns)
            let grid = Grid(size: size, rows: rows, columns: columns)
            Canvas { context, _ in
                for (index, cells) in ranges.enumerated() {
                    let band = mosaic.bands[index]
                    let free = band.kind == .free
                    let raised = highlight == index
                    let levels = free || contrast == .increased ? 1 : 6
                    var paths = Array(repeating: Path(), count: levels)
                    for cell in cells {
                        let x = cell / rows, y = cell % rows
                        let level = levels == 1 ? 0 : Self.brightness(column: x, row: y, rows: rows)
                        let rect = grid.cell(cell, free: free)
                        let radius = rect.width * 0.23
                        paths[level].addRoundedRect(in: rect, cornerSize: CGSize(width: radius, height: radius))
                    }
                    let shade: GraphicsContext.Shading
                    if band.kind == .used {
                        let colors = scheme == .dark
                            ? [Color(red: 0.65, green: 0.54, blue: 1), Color(red: 0.30, green: 0.65, blue: 1), Color(red: 0.2, green: 0.94, blue: 0.77)]
                            : [Color(red: 0.40, green: 0.27, blue: 0.80), Color(red: 0.06, green: 0.44, blue: 0.88), EbbTheme.tide]
                        let edge = grid.dx * CGFloat(cells.count) / CGFloat(rows)
                        shade = .linearGradient(Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: edge, y: 0))
                    } else {
                        shade = .color(band.kind.color)
                    }
                    for (level, path) in paths.enumerated() {
                        let strength = levels == 1 ? 1 : 0.48 + Double(level) * 0.104
                        context.opacity = raised ? min(1, strength + 0.22) : highlight == nil ? strength : strength * 0.32
                        context.fill(path, with: shade)
                    }
                }
            }
            .accessibilityHidden(true)
            if let scan, mosaic.bands.first?.kind == .used, let used = ranges.first, !used.isEmpty {
                StorageScanLight(live: scan, grid: grid, used: used)
                    .frame(width: size.width, height: size.height)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            if let hover {
                ForEach(ranges.indices, id: \.self) { index in
                    let rects = StorageMosaic.hitRects(ranges[index], rows: rows, columns: columns, size: size)
                    ForEach(rects.indices, id: \.self) { slot in
                        let rect = rects[slot]
                        Color.clear.frame(width: rect.width, height: rect.height)
                            .contentShape(Rectangle())
                            .onHover { inside in
                                if inside { hover(index) }
                                else if highlight == index { hover(nil) }
                            }
                            .onTapGesture { select?(index) }
                            .accessibilityHidden(true)
                            .offset(x: rect.minX, y: rect.minY)
                    }
                }
            }
        }
    }
}
