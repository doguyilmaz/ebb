import EbbCore
import SwiftUI

struct SourceFlowLayout {
    let nodes: [FlowNodePlacement]
    let ribbons: [FlowRibbon]

    init(graph: SourceGraph, size: CGSize) {
        let columns = (0..<3).map { column in graph.nodes.filter { $0.column == column }.sorted { $0.bytes > $1.bytes } }
        let rows = max(1, columns.map(\.count).max() ?? 1)
        let width = min(170, size.width * 0.24)
        let maximum = max(1, columns.map { $0.reduce(Double(0)) { $0 + Double($1.bytes) } }.max() ?? 1)
        let scale = max(0, size.height - 42 - CGFloat(rows) * 44 - CGFloat(rows - 1) * 10) / maximum
        let x: [CGFloat] = [0, (size.width - width) / 2, size.width - width]
        var placed: [FlowNodePlacement] = []
        for column in 0..<3 {
            var y: CGFloat = 32
            for (index, node) in columns[column].enumerated() {
                let flowHeight = CGFloat(node.bytes) * scale
                let height = 44 + flowHeight
                placed.append(FlowNodePlacement(node: node, rect: CGRect(x: x[column], y: y, width: width, height: height), flowHeight: flowHeight, colorIndex: index % 8))
                y += height + 10
            }
        }
        nodes = placed
        let byID = Dictionary(uniqueKeysWithValues: placed.map { ($0.id, $0) })
        let ordered = graph.links.sorted {
            let first = byID[$0.from]?.rect.midY ?? 0
            let second = byID[$1.from]?.rect.midY ?? 0
            if first != second { return first < second }
            return (byID[$0.to]?.rect.midY ?? 0) < (byID[$1.to]?.rect.midY ?? 0)
        }
        var outgoing: [String: CGFloat] = [:]
        var incoming: [String: CGFloat] = [:]
        var paths: [FlowRibbon] = []
        for link in ordered {
            guard let source = byID[link.from], let target = byID[link.to], link.bytes > 0 else { continue }
            let thickness = CGFloat(link.bytes) * scale
            let start = CGPoint(x: source.rect.maxX, y: source.flowY + outgoing[link.from, default: 0])
            let end = CGPoint(x: target.rect.minX, y: target.flowY + incoming[link.to, default: 0])
            let middle = (start.x + end.x) / 2
            var path = Path()
            path.move(to: start)
            path.addCurve(to: end, control1: CGPoint(x: middle, y: start.y), control2: CGPoint(x: middle, y: end.y))
            path.addLine(to: CGPoint(x: end.x, y: end.y + thickness))
            path.addCurve(to: CGPoint(x: start.x, y: start.y + thickness), control1: CGPoint(x: middle, y: end.y + thickness), control2: CGPoint(x: middle, y: start.y + thickness))
            path.closeSubpath()
            paths.append(FlowRibbon(from: link.from, to: link.to, path: path, bytes: link.bytes, thickness: thickness, start: start, end: end, colorIndex: source.colorIndex))
            outgoing[link.from, default: 0] += thickness
            incoming[link.to, default: 0] += thickness
        }
        ribbons = paths
    }
}
