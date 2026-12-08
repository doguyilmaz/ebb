import EbbCore
import Foundation

struct DiskMapHoverContext {
    let id = UUID()
    let root: DiskNode
    let base: String
    private(set) var nodes: [DiskMapHoverItem: DiskNode]?
    init(root: DiskNode, base: String) {
        self.root = root
        self.base = base
    }

    // List and Large Files share the folder context but have no linked hover receivers.
    mutating func prepareForInteraction() {
        guard nodes == nil else { return }
        var index: [DiskMapHoverItem: DiskNode] = [:]
        func visit(_ parent: DiskNode, path: String, depth: Int, allocated: Bool, unique: Bool) {
            guard depth <= SunburstLayout.maximumDepth, let children = parent.children, !children.isEmpty else { return }
            let prefix = path.hasSuffix("/") ? path : path + "/"
            for child in children {
                let inAllocated = allocated && child.alloc > 0
                let inUnique = unique && child.unique > 0
                // The Contents list can also focus a zero-size direct child.
                let inContents = depth == 1 && (child.kind < 3 || child.isMapSummary)
                guard inAllocated || inUnique || inContents else { continue }
                let childPath = prefix + child.name
                index[DiskMapHoverItem(node: child, path: childPath)] = child
                if inAllocated || inUnique {
                    visit(child, path: childPath, depth: depth + 1, allocated: inAllocated, unique: inUnique)
                }
            }
        }
        visit(root, path: base, depth: 1, allocated: true, unique: true)
        nodes = index
    }
}
