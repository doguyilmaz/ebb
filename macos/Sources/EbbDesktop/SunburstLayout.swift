import EbbCore
import Foundation

enum SunburstLayout {
    static func parts(root: DiskNode, base: String, unique: Bool) -> [DiskChartPart] {
        var result: [DiskChartPart] = []
        func walk(_ parent: DiskNode, path: String, start: Double, end: Double, depth: Int, color: Int) {
            guard depth <= 4 else { return }
            let children = (parent.children ?? []).filter { unique ? $0.unique > 0 : $0.alloc > 0 }
            let total = max(Double(unique ? parent.unique : parent.alloc), children.reduce(0) { $0 + Double(unique ? $1.unique : $1.alloc) })
            guard total > 0 else { return }
            var angle = start
            for (index, child) in children.enumerated() {
                let next = angle + (end - start) * Double(unique ? child.unique : child.alloc) / total
                let childPath = (path.hasSuffix("/") ? path : path + "/") + child.name
                let slot = depth == 1 ? index % 8 : color
                result.append(DiskChartPart(node: child, path: childPath, start: angle, end: next, depth: depth, colorIndex: slot))
                walk(child, path: childPath, start: angle, end: next, depth: depth + 1, color: slot)
                angle = next
            }
        }
        walk(root, path: base, start: -.pi / 2, end: .pi * 1.5, depth: 1, color: 0)
        return result
    }
}
