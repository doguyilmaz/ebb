import AppKit

/// One continuous engraving per branch, clipped to the individual tiles.
@MainActor
enum DiskMapRelief {
    static func layers(for regions: [DiskMapRegion], shapes: [DiskMapLayer], mode: ExplorerMode) -> [CALayer] {
        guard let surface = shapes.first?.superlayer, let scale = shapes.first?.contentsScale else { return [] }
        var groups: [Range<Int>] = []
        var start = 0
        for index in regions.indices.dropFirst() where regions[index].part.depth == 1 {
            groups.append(start..<index)
            start = index
        }
        groups.append(start..<regions.count)
        var budget: CGFloat = 4_000_000
        var result: [CALayer] = []
        let branches = groups.compactMap { range -> (Range<Int>, CGRect)? in
            guard !regions[range.lowerBound].part.node.isMapSummary else { return nil }
            let frame = regions[range].reduce(CGRect.null) { $0.union($1.shapeBounds) }
            guard frame.width >= 72, frame.height >= 32 else { return nil }
            return (range, frame)
        }.sorted { $0.1.width * $0.1.height > $1.1.width * $1.1.height }
        var stamped = false
        for (range, frame) in branches {
            let pixels = frame.width * frame.height * scale * scale
            guard pixels <= budget else { continue }
            let mask = CGMutablePath()
            var canvas = CGRect.zero
            for index in range {
                let region = regions[index]
                guard !region.part.node.isMapSummary, mode != .treemap || !region.isBranch else { continue }
                for gap in region.columnGaps where gap.height > 4 {
                    let rect = gap.insetBy(dx: 1, dy: 1).offsetBy(dx: -frame.minX, dy: -frame.minY)
                    mask.addRoundedRect(in: rect, cornerWidth: 3, cornerHeight: 3)
                }
                let tile = region.columnGaps.isEmpty ? region.shapeBounds : region.labelRect
                guard let area = freeArea(tile, layer: shapes[index]) else { continue }
                let rect = area.offsetBy(dx: -frame.minX, dy: -frame.minY)
                if min(rect.width, rect.height) > min(canvas.width, canvas.height) { canvas = rect }
                let radius = min(3, min(rect.width, rect.height) / 2)
                mask.addRoundedRect(in: rect, cornerWidth: radius, cornerHeight: radius)
            }
            guard !mask.isEmpty else { continue }
            let slot = regions[range.lowerBound].part.colorIndex
            let field = mask.boundingBoxOfPath
            let stamp = !stamped && min(canvas.width, canvas.height) >= 32
            let path = mode == .treemap ? rings(in: field, slot: slot, stamp: stamp ? canvas : nil) : waves(in: field, slot: slot)
            stamped = stamped || stamp
            let art = CALayer()
            art.frame = frame
            art.zPosition = CGFloat(shapes.count + 1)
            art.contentsScale = scale
            let clip = CAShapeLayer()
            clip.frame = art.bounds
            clip.contentsScale = scale
            clip.path = mask
            art.mask = clip
            for (offset, color) in [(CGFloat(1), NSColor.black.withAlphaComponent(0.16)),
                                    (CGFloat(0), NSColor.white.withAlphaComponent(0.32))] {
                let line = CAShapeLayer()
                line.frame = art.bounds.offsetBy(dx: 0, dy: offset)
                line.path = path
                line.fillColor = color.cgColor
                line.contentsScale = scale
                art.addSublayer(line)
            }
            surface.addSublayer(art)
            result.append(art)
            budget -= pixels
            if result.count == 10 { break }
        }
        return result
    }

    static func freeArea(_ bounds: CGRect, layer: DiskMapLayer) -> CGRect? {
        guard bounds.width > 6, bounds.height > 2 else { return nil }
        let rect = bounds.insetBy(dx: 1, dy: min(1, bounds.height * 0.08))
        guard let name = layer.nameText, !name.isHidden else { return rect }
        let amount = layer.sizeText.flatMap { $0.isHidden ? nil : $0 }
        let top = max(name.frame.maxY, amount?.frame.maxY ?? 0) + 3
        if top + 21 < rect.maxY {
            return CGRect(x: rect.minX, y: top, width: rect.width, height: rect.maxY - top)
        }
        guard !name.isWrapped, let text = name.string as? String else { return nil }
        let font = NSFont.systemFont(ofSize: name.fontSize, weight: .medium)
        let x = name.frame.minX + ceil((text as NSString).size(withAttributes: [.font: font]).width) + 10
        let end = (amount?.frame.minX ?? rect.maxX) - 4
        guard end - x > 40 else { return nil }
        return CGRect(x: x, y: rect.minY, width: end - x, height: rect.height)
    }

    private static func rings(in field: CGRect, slot: Int, stamp: CGRect?) -> CGPath {
        let path = CGMutablePath()
        let size = min(field.width, field.height)
        let pitch = min(24, max(10, size / 9))
        let cx = slot.isMultiple(of: 3) ? 0.18 : 0.84
        let cy = slot.isMultiple(of: 2) ? 0.22 : 0.81
        var center = CGPoint(x: field.minX + field.width * cx, y: field.minY + field.height * cy)
        let phase = CGFloat(slot % 12) * .pi / 6
        let rows = min(22, Int(hypot(field.width, field.height) / pitch) + 1)
        if let stamp {
            let radius = min(pitch * 1.23, min(stamp.width, stamp.height) * 0.39)
            center = CGPoint(x: max(stamp.midX, stamp.maxX - 2.45 * radius),
                             y: max(stamp.midY, stamp.maxY - 2.2 * radius))
            let transform = CGAffineTransform(translationX: center.x, y: center.y)
                .scaledBy(x: radius / 106, y: radius / 106).translatedBy(x: -512, y: -512)
            path.addPath(EbbBrandMark.crescentPath(), transform: transform)
            let wave = EbbBrandMark.wavePath().copy(strokingWithWidth: 19.6, lineCap: .round, lineJoin: .round, miterLimit: 1)
            path.addPath(wave, transform: transform)
        }
        for row in 2...max(rows, 2) {
            let r = CGFloat(row) * pitch
            let width: CGFloat = row % 4 == 2 ? pitch * 0.50 : (row % 2 == 0 ? 2.4 : 1.4)
            let start = phase + CGFloat(row) * 0.38
            let end = start + .pi * (row.isMultiple(of: 2) ? 1.57 : 1.85)
            path.move(to: CGPoint(x: center.x + r * cos(start), y: center.y + r * sin(start)))
            path.addArc(center: center, radius: r, startAngle: start, endAngle: end, clockwise: false)
            path.addArc(center: center, radius: r - width, startAngle: end, endAngle: start, clockwise: true)
            path.closeSubpath()
        }
        return path
    }

    private static func waves(in field: CGRect, slot: Int) -> CGPath {
        let path = CGMutablePath()
        let spacing = min(13, max(6, field.height / 8))
        let count = min(24, max(3, Int(field.height / spacing)))
        let amplitude = min(54, field.height * 0.4)
        let phase = CGFloat(slot % 4) / 6
        for row in 0..<count {
            let t = CGFloat(row) / CGFloat(count - 1)
            let y = field.midY + (t - 0.5) * CGFloat(count - 1) * spacing
            let width = row == count / 2 ? spacing * 0.45 : 1.45
            let left = field.minX - field.width * phase
            let span = field.width * 0.52
            path.move(to: CGPoint(x: left, y: y))
            for segment in 0..<3 {
                let x = left + CGFloat(segment) * span
                let dy = amplitude * (segment.isMultiple(of: 2) ? -1 : 1) * (0.55 + t * 0.7)
                path.addCurve(to: CGPoint(x: x + span, y: y),
                              control1: CGPoint(x: x + span / 3, y: y + dy),
                              control2: CGPoint(x: x + 2 * span / 3, y: y + dy))
            }
            path.addLine(to: CGPoint(x: left + 3 * span, y: y + width))
            for segment in (0..<3).reversed() {
                let x = left + CGFloat(segment) * span
                let dy = amplitude * (segment.isMultiple(of: 2) ? -1 : 1) * (0.55 + t * 0.7)
                path.addCurve(to: CGPoint(x: x, y: y + width),
                              control1: CGPoint(x: x + 2 * span / 3, y: y + width + dy),
                              control2: CGPoint(x: x + span / 3, y: y + width + dy))
            }
            path.closeSubpath()
        }
        return path
    }
}
