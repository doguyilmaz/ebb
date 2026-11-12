import CoreGraphics
import Foundation

// Geometry is built only for new data or view sizes, never by pointer movement.
enum DiskMapGeometry {
    static func regions(_ configuration: DiskMapConfiguration, size: CGSize) -> [DiskMapRegion] {
        guard min(size.width, size.height) >= 48 else { return [] }
        let bounds = CGRect(origin: .zero, size: size)
        if configuration.mode == .treemap {
            return NestedTreemapLayout.tiles(root: configuration.root, base: configuration.base, unique: configuration.unique, bounds: bounds.insetBy(dx: 4, dy: 4)).compactMap { tile in
                let rect = tile.rect.insetBy(dx: 0.75, dy: 0.75)
                guard rect.width > 1, rect.height > 1 else { return nil }
                let label = tile.hasChildren ? CGRect(x: rect.minX + 8, y: rect.minY + 5, width: max(0, rect.width - 16), height: 17) : rect.insetBy(dx: 10, dy: 9)
                return DiskMapRegion(part: tile.part, shape: CGPath(roundedRect: rect, cornerWidth: 4, cornerHeight: 4, transform: nil), labelRect: label, showsSize: !tile.hasChildren)
            }
        }
        let parts = SunburstLayout.parts(root: configuration.root, base: configuration.base, unique: configuration.unique)
        let depth = CGFloat(max(1, parts.map(\.depth).max() ?? 1))
        if configuration.mode == .icicle {
            let width = bounds.width / depth
            return parts.compactMap { part in
                let y = (part.start + .pi / 2) / (.pi * 2) * bounds.height
                let height = (part.end - part.start) / (.pi * 2) * bounds.height
                let rect = CGRect(x: CGFloat(part.depth - 1) * width, y: y, width: width, height: height).insetBy(dx: 1.5, dy: 1.5)
                guard rect.width > 1, rect.height > 1 else { return nil }
                return DiskMapRegion(part: part, shape: CGPath(roundedRect: rect, cornerWidth: 4, cornerHeight: 4, transform: nil), labelRect: rect.insetBy(dx: 10, dy: 8), showsSize: rect.height > 50)
            }
        }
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
            let path = CGMutablePath()
            path.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
            path.addArc(center: center, radius: inner, startAngle: end, endAngle: start, clockwise: true)
            path.closeSubpath()
            let middle = (start + end) / 2
            let distance = (inner + radius) / 2
            let width = min(110, max(0, (end - start) * distance - 16))
            let label = width > 44 && radius - inner > 24 ? CGRect(x: center.x + cos(middle) * distance - width / 2, y: center.y + sin(middle) * distance - 8, width: width, height: 16) : .zero
            var rotation = middle + .pi / 2
            if cos(rotation) < 0 { rotation += .pi }
            return DiskMapRegion(part: part, shape: path, labelRect: label, showsSize: false, rotation: rotation)
        }
    }
}
