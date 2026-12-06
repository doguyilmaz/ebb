import EbbCore
import Foundation

enum NestedTreemapLayout {
    static func tiles(root: DiskNode, base: String, unique: Bool, bounds: CGRect) -> [TreemapTile] {
        var result: [TreemapTile] = []
        func layout(_ parent: DiskNode, base: String, bounds: CGRect, depth: Int, color: Int, folder: Int?) {
            guard depth <= 4, bounds.width > 4, bounds.height > 4 else { return }
            let entries = Array((parent.children ?? []).enumerated()).filter { unique ? $0.element.unique > 0 : $0.element.alloc > 0 }
            let rectangles = TreemapLayout.rectangles(weights: entries.map { Double(unique ? $0.element.unique : $0.element.alloc) }, in: bounds)
            for (rectangleIndex, entry) in entries.enumerated() {
                let (index, node) = entry
                let rect = rectangles[rectangleIndex].insetBy(dx: 1, dy: 1)
                let drawableRect = rect.insetBy(dx: 0.75, dy: 0.75)
                guard drawableRect.width > 1, drawableRect.height > 1 else { continue }
                let path = (base.hasSuffix("/") ? base : base + "/") + node.name
                let slot = depth == 1 ? index : color
                let childFolder = DiskChartPart.folderSlot(for: node, depth: depth, sibling: index, parent: folder)
                let part = DiskChartPart(node: node, path: path, start: 0, end: 0, depth: depth, colorIndex: slot,
                                         siblingIndex: index, nestedFolderSlot: childFolder)
                let tileIndex = result.count
                result.append(TreemapTile(part: part, rect: drawableRect, hasChildren: false))
                if depth < 4, let children = node.children, !children.isEmpty, rect.width > 90, rect.height > 70 {
                    let inside = CGRect(x: rect.minX + 3, y: rect.minY + 25, width: rect.width - 6, height: rect.height - 28)
                    layout(node, base: path, bounds: inside, depth: depth + 1, color: slot, folder: childFolder)
                    result[tileIndex].hasChildren = result.count > tileIndex + 1
                }
            }
        }
        layout(root, base: base, bounds: bounds, depth: 1, color: 0, folder: nil)
        return result
    }
}
