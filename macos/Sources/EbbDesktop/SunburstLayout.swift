import EbbCore
import Foundation

enum SunburstLayout {
    static func parts(root: DiskNode, base: String, unique: Bool) -> [DiskChartPart] {
        var result: [DiskChartPart] = []
        func walk(_ parent: DiskNode, path: String, start: Double, end: Double, depth: Int, color: Int) {
            guard depth <= 4 else { return }
            let children = Array((parent.children ?? []).enumerated()).filter { unique ? $0.element.unique > 0 : $0.element.alloc > 0 }
            let total = max(Double(unique ? parent.unique : parent.alloc), children.reduce(0) { $0 + Double(unique ? $1.element.unique : $1.element.alloc) })
            guard total > 0 else { return }
            var angle = start
            for (index, child) in children {
                let next = angle + (end - start) * Double(unique ? child.unique : child.alloc) / total
                let childPath = (path.hasSuffix("/") ? path : path + "/") + child.name
                let slot = depth == 1 ? index : color
                result.append(DiskChartPart(node: child, path: childPath, start: angle, end: next,
                                            depth: depth, colorIndex: slot, siblingIndex: index))
                walk(child, path: childPath, start: angle, end: next, depth: depth + 1, color: slot)
                angle = next
            }
        }
        walk(root, path: base, start: -.pi / 2, end: .pi * 1.5, depth: 1, color: 0)
        return result
    }
}
