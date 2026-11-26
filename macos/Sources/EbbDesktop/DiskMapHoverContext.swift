import EbbCore
import Foundation

struct DiskMapHoverContext {
    let id = UUID()
    let root: DiskNode
    let base: String
    let parts: [DiskMapHoverItem: DiskChartPart]
    init(root: DiskNode, base: String) {
        self.root = root; self.base = base
        var parts: [DiskMapHoverItem: DiskChartPart] = [:]
        for unique in [false, true] {
            for part in SunburstLayout.parts(root: root, base: base, unique: unique) { parts[part.hoverItem] = part }
        }
        let prefix = base.hasSuffix("/") ? base : base + "/"
        // Zero-size entries still exist in Contents, even though they have no shape on the map.
        for (index, node) in (root.children ?? []).enumerated() where node.alloc == 0 && node.unique == 0 && (node.kind < 3 || node.isMapSummary) {
            let part = DiskChartPart(node: node, path: prefix + node.name, start: 0, end: 0, depth: 1, colorIndex: index, siblingIndex: index)
            parts[part.hoverItem] = part
        }
        self.parts = parts
    }
}
