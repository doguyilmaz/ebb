import EbbCore
import Foundation

enum NestedTreemapLayout {
    static func tiles(root: DiskNode, base: String, unique: Bool, bounds: CGRect) -> [TreemapTile] {
        var result: [TreemapTile] = []
        func layout(_ parent: DiskNode, base: String, bounds: CGRect, depth: Int, color: Int) {
            guard depth <= 4, bounds.width > 4, bounds.height > 4 else { return }
            let entries = Array((parent.children ?? []).enumerated()).filter { unique ? $0.element.unique > 0 : $0.element.alloc > 0 }
            let rectangles = TreemapLayout.rectangles(weights: entries.map { Double(unique ? $0.element.unique : $0.element.alloc) }, in: bounds)
            for (rectangleIndex, entry) in entries.enumerated() {
                let (index, node) = entry
                let rect = rectangles[rectangleIndex].insetBy(dx: 1, dy: 1)
                guard rect.width > 0, rect.height > 0 else { continue }
                let path = (base.hasSuffix("/") ? base : base + "/") + node.name
                let slot = depth == 1 ? index % 8 : color
                let nested = depth < 4 && !(node.children ?? []).isEmpty && rect.width > 90 && rect.height > 70
                let part = DiskChartPart(node: node, path: path, start: 0, end: 0, depth: depth, colorIndex: slot)
                result.append(TreemapTile(part: part, rect: rect, hasChildren: nested))
                if nested {
                    let inside = CGRect(x: rect.minX + 3, y: rect.minY + 25, width: rect.width - 6, height: rect.height - 28)
                    layout(node, base: path, bounds: inside, depth: depth + 1, color: slot)
                }
            }
        }
        layout(root, base: base, bounds: bounds, depth: 1, color: 0)
        return result
    }
}
