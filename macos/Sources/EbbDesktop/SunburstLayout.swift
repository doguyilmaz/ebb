import EbbCore
import Foundation

enum SunburstLayout {
    static let maximumDepth = 4

    static func parts(root: DiskNode, base: String, unique: Bool, includesFolderTints: Bool = false,
                      includesSpan: (Double) -> Bool = { _ in true }) -> [DiskChartPart] {
        var result: [DiskChartPart] = []
        func walk(_ parent: DiskNode, path: String, start: Double, end: Double, depth: Int, color: Int, folder: Int?) {
            guard depth <= maximumDepth, let children = parent.children, !children.isEmpty else { return }
            let total = max(Double(unique ? parent.unique : parent.alloc), children.reduce(0) { $0 + Double(unique ? $1.unique : $1.alloc) })
            guard total > 0 else { return }
            var angle = start
            let prefix = path.hasSuffix("/") ? path : path + "/"
            for (index, child) in children.enumerated() {
                let bytes = unique ? child.unique : child.alloc
                guard bytes > 0 else { continue }
                let childStart = angle
                angle += (end - start) * Double(bytes) / total
                guard includesSpan(angle - childStart) else { continue }
                let childPath = prefix + child.name
                let slot = depth == 1 ? index : color
                let childFolder = includesFolderTints
                    ? DiskChartPart.folderSlot(for: child, depth: depth, sibling: index, parent: folder) : nil
                result.append(DiskChartPart(node: child, path: childPath, start: childStart, end: angle,
                                            depth: depth, colorIndex: slot, siblingIndex: index, nestedFolderSlot: childFolder))
                walk(child, path: childPath, start: childStart, end: angle, depth: depth + 1, color: slot, folder: childFolder)
            }
        }
        walk(root, path: base, start: -.pi / 2, end: .pi * 1.5, depth: 1, color: 0, folder: nil)
        return result
    }
}
