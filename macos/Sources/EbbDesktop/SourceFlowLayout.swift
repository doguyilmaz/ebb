import EbbCore
import SwiftUI

struct SourceFlowLayout {
    private static let topInset: CGFloat = 34
    private static let bottomInset: CGFloat = 24
    private static let minNodeHeight: CGFloat = 44
    private static let rowGap: CGFloat = 10
    private static let sideInset: CGFloat = 12
    private static let barWidth: CGFloat = 10
    private static let barGap: CGFloat = 6

    let nodes: [FlowNodePlacement]
    let ribbons: [FlowRibbon]

    static func minimumHeight(_ graph: SourceGraph) -> CGFloat {
        let rows = max(1, (0..<3).map { column in graph.nodes.filter { $0.column == column }.count }.max() ?? 1)
        return max(420, topInset + bottomInset + CGFloat(rows) * minNodeHeight + CGFloat(rows - 1) * rowGap + (rows > 8 ? 120 : 40))
    }

    init(graph: SourceGraph, size: CGSize) {
        var seen: Set<String> = []
        let valid = graph.nodes.filter { (0..<3).contains($0.column) && seen.insert($0.id).inserted }
        let columns = (0..<3).map { column in valid.filter { $0.column == column }.sorted { $0.bytes == $1.bytes ? $0.id < $1.id : $0.bytes > $1.bytes } }
        let usableWidth = max(0, size.width - Self.sideInset * 2)
        let labelWidth = usableWidth >= 540
            ? min(196, max(180, floor((usableWidth - 180) / 3)))
            : floor(max(0, usableWidth - (Self.barWidth + Self.barGap) * 2) / 3)
        let availableHeight = max(0, size.height - Self.topInset - Self.bottomInset)
        let maxColumnBytes = max(1, columns.map { $0.reduce(Double(0)) { $0 + Double($1.bytes) } }.max() ?? 1)
        let scale = Self.solveScale(columns: columns, availableHeight: availableHeight, maxColumnBytes: maxColumnBytes)
        let col0BarX = Self.sideInset + labelWidth + Self.barGap
        let col2BarX = max(col0BarX + Self.barWidth, size.width - Self.sideInset - labelWidth - Self.barGap - Self.barWidth)
        let col1X = floor((col0BarX + Self.barWidth + col2BarX - labelWidth) / 2)
        var placed: [FlowNodePlacement] = []
        for column in 0..<3 {
            var y = Self.topInset
            for node in columns[column] {
                let flowHeight = CGFloat(node.bytes) * scale
                let nodeHeight = max(Self.minNodeHeight, flowHeight)
                let barY = y + (nodeHeight - flowHeight) / 2
                let labelY = y + (nodeHeight - Self.minNodeHeight) / 2
                let labelRect: CGRect
                let barRect: CGRect
                let rect: CGRect
                switch column {
                case 0:
                    labelRect = CGRect(x: Self.sideInset, y: labelY, width: labelWidth, height: Self.minNodeHeight)
                    barRect = CGRect(x: col0BarX, y: barY, width: Self.barWidth, height: flowHeight)
                    rect = CGRect(x: Self.sideInset, y: y, width: labelWidth + Self.barGap + Self.barWidth, height: nodeHeight)
                case 1:
                    labelRect = CGRect(x: col1X, y: y, width: labelWidth, height: nodeHeight)
                    barRect = CGRect(x: col1X, y: barY, width: labelWidth, height: flowHeight)
                    rect = labelRect
                default:
                    barRect = CGRect(x: col2BarX, y: barY, width: Self.barWidth, height: flowHeight)
                    labelRect = CGRect(x: col2BarX + Self.barWidth + Self.barGap, y: labelY, width: labelWidth, height: Self.minNodeHeight)
                    rect = CGRect(x: col2BarX, y: y, width: Self.barWidth + Self.barGap + labelWidth, height: nodeHeight)
                }
                placed.append(.init(node: node, rect: rect, labelRect: labelRect, barRect: barRect, flowHeight: flowHeight, colorIndex: SourceFlowColor.index(node.id)))
                y += nodeHeight + Self.rowGap
            }
        }
        nodes = placed
        let byID = Dictionary(uniqueKeysWithValues: placed.map { ($0.id,$0) })
        let ordered = graph.links.sorted {
            let a = (byID[$0.from]?.rect.minY ?? 0, byID[$0.to]?.rect.minY ?? 0, $0.from, $0.to)
            let b = (byID[$1.from]?.rect.minY ?? 0, byID[$1.to]?.rect.minY ?? 0, $0.from, $0.to)
            return a < b
        }
        var outgoing: [String: CGFloat] = [:], incoming: [String: CGFloat] = [:]
        var paths: [FlowRibbon] = []
        for link in ordered {
            guard let source = byID[link.from], let target = byID[link.to], target.node.column == source.node.column+1, link.bytes > 0 else { continue }
            let thickness = CGFloat(link.bytes)*scale
            let start = CGPoint(x: source.barRect.maxX, y: source.flowY+outgoing[link.from,default:0])
            let end = CGPoint(x: target.barRect.minX, y: target.flowY+incoming[link.to,default:0])
            let middle = (start.x+end.x)/2
            var path = Path(); path.move(to: start)
            path.addCurve(to: end, control1: CGPoint(x: middle,y: start.y), control2: CGPoint(x: middle,y: end.y))
            path.addLine(to: CGPoint(x: end.x,y: end.y+thickness))
            path.addCurve(to: CGPoint(x: start.x,y: start.y+thickness), control1: CGPoint(x: middle,y: end.y+thickness), control2: CGPoint(x: middle,y: start.y+thickness)); path.closeSubpath()
            let owner = source.node.column == 1 ? source.id : target.id
            paths.append(.init(from:link.from,to:link.to,path:path,bytes:link.bytes,thickness:thickness,start:start,end:end,colorIndex:SourceFlowColor.index(owner)))
            outgoing[link.from,default:0] += thickness; incoming[link.to,default:0] += thickness
        }
        ribbons = paths
    }

    private static func solveScale(columns: [[SourceNode]], availableHeight: CGFloat, maxColumnBytes: Double) -> CGFloat {
        func columnHeight(_ nodes: [SourceNode], scale: CGFloat) -> CGFloat {
            guard !nodes.isEmpty else { return 0 }
            let total = nodes.reduce(CGFloat(0)) { $0 + max(minNodeHeight, CGFloat($1.bytes) * scale) }
            return total + CGFloat(nodes.count - 1) * rowGap
        }
        guard columns.allSatisfy({ columnHeight($0, scale: 0) <= availableHeight }) else { return 0 }
        var lo: CGFloat = 0
        var hi = availableHeight / CGFloat(maxColumnBytes)
        for _ in 0..<24 {
            let mid = (lo + hi) / 2
            if columns.allSatisfy({ columnHeight($0, scale: mid) <= availableHeight }) { lo = mid }
            else { hi = mid }
        }
        return lo
    }
}
