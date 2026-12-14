import CoreGraphics
import Foundation

// Geometry is built only for new data or view sizes, never by pointer movement.
enum DiskMapGeometry {
    static func regions(_ configuration: DiskMapConfiguration, size: CGSize) -> [DiskMapRegion] {
        guard min(size.width, size.height) >= 48 else { return [] }
        let bounds = CGRect(origin: .zero, size: size)
        if configuration.mode == .treemap {
            return NestedTreemapLayout.tiles(root: configuration.root, base: configuration.base, unique: configuration.unique, bounds: bounds.insetBy(dx: 4, dy: 4)).map { tile in
                let rect = tile.rect
                let label = tile.hasChildren ? CGRect(x: rect.minX + 8, y: rect.minY + 5, width: max(0, rect.width - 16), height: 20) : rect.insetBy(dx: 10, dy: 9)
                return DiskMapRegion(part: tile.part, shape: CGPath(roundedRect: rect, cornerWidth: 4, cornerHeight: 4, transform: nil), labelRect: label, showsSize: !tile.hasChildren, isBranch: tile.hasChildren)
            }
        }
        if configuration.mode == .icicle {
            return columnRegions(configuration, bounds: bounds)
        }
        let parts = SunburstLayout.parts(root: configuration.root, base: configuration.base, unique: configuration.unique)
        let depth = CGFloat(max(1, parts.map(\.depth).max() ?? 1))
        let outer = max(1, min(size.width, size.height) / 2 - 18)
        let hole = outer * 0.34
        let band = (outer - hole) / depth
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        return parts.map { part in
            let inner = hole + CGFloat(part.depth - 1) * band + 1.2
            let radius = hole + CGFloat(part.depth) * band - 1.2
            let gap = min((part.end - part.start) * 0.12, 1.3 / Double(radius))
            let start = part.start + gap
            let end = part.end - gap
            let path = SunburstArc.path(center: center, inner: inner, outer: radius, start: start, end: end)
            let middle = (start + end) / 2
            let distance = (inner + radius) / 2
            // A tangent label must clear both sector edges and the outer curve.
            // Its inner edge has the smallest angular allowance, its outer corners the least radial room.
            let halfHeight: CGFloat = 10
            let angularWidth = (end - start) * (distance - halfHeight) - 8
            var label = CGRect.zero
            if radius - inner > 29, angularWidth > 60 {
                let outerEdge = distance + halfHeight
                let chord = 2 * sqrt(max(0, radius * radius - outerEdge * outerEdge))
                let width = min(angularWidth, chord - 8)
                if width > 60 {
                    label = CGRect(x: center.x + cos(middle) * distance - width / 2,
                                   y: center.y + sin(middle) * distance - halfHeight, width: width, height: 2 * halfHeight)
                }
            }
            var rotation = middle + .pi / 2
            if cos(rotation) < 0 { rotation += .pi }
            return DiskMapRegion(part: part, shape: path, labelRect: label, showsSize: false, rotation: rotation)
        }
    }

    private static func columnRegions(_ configuration: DiskMapConfiguration, bounds: CGRect) -> [DiskMapRegion] {
        let inset: CGFloat = 1.5
        func points(_ span: Double) -> CGFloat { span / (.pi * 2) * bounds.height }
        let parts = SunburstLayout.parts(root: configuration.root, base: configuration.base,
                                         unique: configuration.unique, includesFolderTints: true) { span in
            points(span) > inset * 2 + 1
        }
        guard let deepest = parts.lazy.map(\.depth).max() else { return [] }

        // Leave the widest lane to terminal items. Byte share still maps to
        // height, and short branches can fill the remaining width.
        let ancestorWidth = min(204, bounds.width / CGFloat(deepest + 1))
        var partialEnds = [Double](repeating: -.infinity, count: deepest + 1)
        return parts.indices.map { index in
            let part = parts[index]
            let y = points(part.start + .pi / 2)
            let height = points(part.end - part.start)
            let next = index + 1
            // Parts are in preorder and a child cannot be taller than its parent.
            let isBranch = next < parts.endIndex && parts[next].depth > part.depth
            let left = CGFloat(part.depth - 1) * ancestorWidth
            let right = isBranch ? CGFloat(part.depth) * ancestorWidth : bounds.maxX
            var rect = CGRect(x: left, y: y, width: right - left, height: height).insetBy(dx: inset, dy: inset)
            if !isBranch, height < 14, part.start < partialEnds[part.depth] {
                let top = index > 0 && parts[index - 1].end == part.start ? 0.4 : inset
                let bottom = next < parts.count && parts[next].start == part.end && part.end < partialEnds[part.depth] ? 0.4 : inset
                rect.origin.y = y + top
                rect.size.height = height - top - bottom
            }
            let labelInset: CGFloat = rect.height < 24 ? 1 : rect.height < 36 ? 2 : 8
            let shape = CGMutablePath()
            shape.addRoundedRect(in: rect, cornerWidth: 4, cornerHeight: 4)
            var gaps: [CGRect] = []
            if isBranch {
                // A run of children too thin to draw belongs to their enclosing folder.
                var cursor = part.start
                func includeGap(until end: Double) {
                    let height = points(end - cursor)
                    guard height > inset * 2 + 1 else { return }
                    let gap = CGRect(x: right, y: points(cursor + .pi / 2), width: bounds.maxX - right,
                                     height: height).insetBy(dx: inset, dy: inset)
                    gaps.append(gap)
                    shape.addRoundedRect(in: gap, cornerWidth: 4, cornerHeight: 4)
                }
                for child in parts[next...] {
                    if child.depth <= part.depth { break }
                    guard child.depth == part.depth + 1 else { continue }
                    includeGap(until: child.start)
                    cursor = child.end
                }
                includeGap(until: part.end)
                if !gaps.isEmpty { partialEnds[part.depth + 1] = part.end }
            }
            return DiskMapRegion(part: part, shape: shape, labelRect: rect.insetBy(dx: 10, dy: labelInset),
                                 showsSize: rect.height > 50, isBranch: isBranch, columnGaps: gaps)
        }
    }
}
