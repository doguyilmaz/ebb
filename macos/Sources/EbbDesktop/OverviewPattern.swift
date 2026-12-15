import AppKit

enum OverviewStyle: String, CaseIterable {
    case orbit = "Orbit"
    case mosaic = "Mosaic"
    case rings = "Rings"
    case flow = "Flow"

    var patterned: Bool { self == .orbit || self == .mosaic }
    var hasCenter: Bool { self == .orbit || self == .rings }
    var help: String {
        switch self {
        case .orbit: "Each arc shows one item's share of this scan."
        case .mosaic: "Tile area shows disk usage. Expand the map to see smaller items."
        case .rings: "Follow each folder outwards to see its contents."
        case .flow: "Compare the five largest items by the width of each band at the bottom."
        }
    }
}

/// The geometry for hit testing stays continuous across the spaces between cells.
enum OverviewPattern {
    static func outerRadius(_ size: CGSize) -> CGFloat { min(size.width, size.height) * 0.47 }
    static func innerRadius(_ size: CGSize) -> CGFloat { outerRadius(size) * 0.49 }

    static func regions(_ config: DiskMapConfiguration, size: CGSize) -> [DiskMapRegion] {
        guard min(size.width, size.height) >= 48 else { return [] }
        var parts = OverviewFlow.topLevel(config)
        if config.overviewSlots.isEmpty { parts.sort { $0.node.alloc > $1.node.alloc } }
        if config.overviewStyle == .mosaic {
            var weights = parts.map { Double($0.node.alloc) }
            let remainder = Double(config.root.alloc) - weights.reduce(0, +)
            if remainder > 0 { weights.append(remainder) }
            let rectangles = TreemapLayout.rectangles(weights: weights, in: CGRect(origin: .zero, size: size))
            return zip(parts, rectangles).compactMap { part, rect in
                guard rect.width > 2, rect.height > 2 else { return nil }
                let inset = min(3, min(rect.width, rect.height) * 0.12)
                let frame = rect.insetBy(dx: inset, dy: inset)
                let corner = min(11, min(frame.width, frame.height) / 4)
                let shape = CGPath(roundedRect: frame, cornerWidth: corner, cornerHeight: corner, transform: nil)
                return DiskMapRegion(part: part, shape: shape, labelRect: .zero, showsSize: false)
            }
        }
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let outer = outerRadius(size)
        var angle = -Double.pi / 2
        return parts.compactMap { item in
            let span = item.end - item.start
            let gap = min((parts.count > 18 ? 1 : 2) / outer, span * 0.12)
            let part = DiskChartPart(node: item.node, path: item.path, start: angle + gap,
                                     end: angle + span - gap, depth: 1, colorIndex: item.colorIndex,
                                     siblingIndex: item.siblingIndex)
            angle += span
            guard span * outer >= 0.5 else { return nil }
            let path = SunburstArc.path(center: center, inner: innerRadius(size), outer: outer,
                                        start: part.start, end: part.end)
            return DiskMapRegion(part: part, shape: path, labelRect: .zero, showsSize: false)
        }
    }

    @MainActor
    static func render(_ region: DiskMapRegion, on shape: DiskMapLayer, style: OverviewStyle, scale: CGFloat) {
        let part = region.part
        let color = part.node.isMapSummary ? NSColor.secondaryLabelColor :
            EbbTheme.nativePalette[part.colorIndex % EbbTheme.nativePalette.count]
        let contrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let background: CGFloat = style == .orbit ? 0.17 : 0.10
        shape.fillColor = color.withAlphaComponent(part.node.isMapSummary ? 0.045 : background).cgColor
        shape.configureOutline(idle: color.withAlphaComponent(contrast ? 0.8 : 0.22).cgColor, focus: nil, focused: false)
        shape.nameText?.isHidden = true
        shape.sizeText?.isHidden = true

        let cells = (0..<5).map { _ in CGMutablePath() }
        if style == .orbit {
            orbit(part, size: shape.bounds.size, cells: cells)
        } else {
            mosaic(region, on: shape, cells: cells, scale: scale)
        }
        let detail = CALayer()
        for (level, path) in cells.enumerated() where !path.isEmpty {
            let layer = CAShapeLayer()
            layer.contentsScale = scale
            layer.path = path
            let intensity = 0.42 + CGFloat(level) * 0.145
            let opacity = part.node.isMapSummary ? intensity * 0.42 : intensity
            layer.fillColor = color.withAlphaComponent(contrast ? 1 : opacity).cgColor
            detail.addSublayer(layer)
        }
        if detail.sublayers?.isEmpty == false { shape.mapDetail = detail }
        else { shape.mapDetail = nil }
    }

    private static func orbit(_ part: DiskChartPart, size: CGSize, cells: [CGMutablePath]) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let inner = innerRadius(size), outer = outerRadius(size)
        let tracks = min(13, max(3, Int((outer - inner) / 9)))
        let pitch = (outer - inner) / CGFloat(tracks)
        let span = part.end - part.start
        for row in 0..<tracks {
            let radius = inner + (CGFloat(row) + 0.5) * pitch
            let count = max(1, Int((span * radius / pitch).rounded()))
            let step = span / Double(count)
            let length = min(step * radius * 0.78, pitch * 1.12)
            let width = pitch * 0.77
            let rect = CGRect(x: -width / 2, y: -length / 2, width: width, height: length)
            let corner = min(width, length) * 0.26
            for column in 0..<count {
                let angle = part.start + (Double(column) + 0.5) * step
                let wave = 0.5 + 0.5 * cos(angle * 3 - Double(row) * 0.46)
                let shimmer = Double((column * 19 + row * 13 + row * column * 3) % 23) / 23
                let level = row == tracks - 1 ? 4 : Int(2.9 * wave + 2.1 * shimmer)
                let transform = CGAffineTransform(translationX: center.x, y: center.y)
                    .rotated(by: angle).translatedBy(x: radius, y: 0)
                cells[level].addRoundedRect(in: rect, cornerWidth: corner, cornerHeight: corner, transform: transform)
            }
        }
    }

    @MainActor
    private static func mosaic(_ region: DiskMapRegion, on shape: DiskMapLayer, cells: [CGMutablePath], scale: CGFloat) {
        let frame = region.shapeBounds
        let title = frame.width > 76 && frame.height > 50
        let subtitle = title && frame.height > 74 && frame.width > 84
        let inset: CGFloat = frame.width > 115 ? 12 : 8
        if title {
            func label(_ layer: CATextLayer, _ string: String, offset: CGFloat, font: NSFont) {
                layer.string = string
                layer.contentsScale = scale
                layer.font = font
                layer.fontSize = font.pointSize
                layer.isWrapped = false
                layer.alignmentMode = .left
                layer.truncationMode = .middle
                layer.foregroundColor = NSColor.labelColor.cgColor
                layer.setAffineTransform(.identity)
                layer.frame = CGRect(x: frame.minX + inset, y: frame.minY + 9 + offset,
                                     width: frame.width - 2 * inset, height: 19)
            }
            label(shape.showNameText(), region.part.node.mapTitle, offset: 0, font: .systemFont(ofSize: 14, weight: .semibold))
            if subtitle {
                label(shape.showSizeText(), DiskFormat.bytes(region.part.node.alloc),
                      offset: 19, font: .monospacedDigitSystemFont(ofSize: 12, weight: .regular))
            }
        }
        guard frame.width > 14, frame.height > 14 else { return }
        let field = frame.insetBy(dx: 7, dy: 7)
        let pitch = max(8, min(shape.bounds.width, shape.bounds.height) / 50)
        let cols = Int(field.width / pitch), rows = Int(field.height / pitch)
        guard cols > 0, rows > 0 else { return }
        let dx = field.width / CGFloat(cols), dy = field.height / CGFloat(rows)
        for x in 0..<cols {
            for y in 0..<rows {
                let px = field.minX + (CGFloat(x) + 0.5) * dx
                let py = field.minY + (CGFloat(y) + 0.5) * dy
                let edge = title ? (subtitle ? 49.0 : 30.0) : 0
                let depth = py - frame.minY - edge
                guard depth > 0 else { continue }
                let wave = 0.5 + 0.5 * sin(px * 0.035 + py * 0.072)
                let glint = Double((x * 83 + y * 47 + x * y * 7) % 37) / 37
                let level = Int(2.5 * wave + 2.5 * glint)
                let side = min(dx, dy) * 0.81 * (title ? min(1, 0.24 + depth / 32) : 1)
                let tile = CGRect(x: px - side / 2, y: py - side / 2, width: side, height: side)
                cells[level].addRoundedRect(in: tile, cornerWidth: side * 0.23, cornerHeight: side * 0.23)
            }
        }
    }
}
