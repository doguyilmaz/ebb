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
        self.parts = parts
    }
}
