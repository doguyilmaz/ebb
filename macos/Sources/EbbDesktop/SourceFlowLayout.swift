import EbbCore
import SwiftUI

struct SourceFlowLayout {
    let nodes: [FlowNodePlacement]
    let ribbons: [FlowRibbon]
    static func minimumHeight(_ graph: SourceGraph) -> CGFloat {
        let rows = max(1, (0..<3).map { column in graph.nodes.filter { $0.column == column }.count }.max() ?? 1)
        return max(420, 48 + CGFloat(rows)*48 + CGFloat(rows-1)*14 + 120)
    }
    init(graph: SourceGraph, size: CGSize) {
        var seen: Set<String> = []
        let valid = graph.nodes.filter { (0..<3).contains($0.column) && seen.insert($0.id).inserted }
        let columns = (0..<3).map { column in valid.filter { $0.column == column }.sorted { $0.bytes == $1.bytes ? $0.id < $1.id : $0.bytes > $1.bytes } }
        let rows = max(1, columns.map(\.count).max() ?? 1)
        let width = min(190, max(0, size.width-24)*0.29)
        let maximum = max(1, columns.map { $0.reduce(Double(0)) { $0 + Double($1.bytes) } }.max() ?? 1)
        let scale = max(0, size.height-48-CGFloat(rows)*48-CGFloat(rows-1)*14)/maximum
        let x: [CGFloat] = [12, (size.width-width)/2, max(12,size.width-12-width)]
        var placed: [FlowNodePlacement] = []
        for column in 0..<3 {
            var y: CGFloat = 36
            for node in columns[column] {
                let flowHeight = CGFloat(node.bytes)*scale
                placed.append(.init(node: node, rect: CGRect(x: x[column], y: y, width: width, height: 48+flowHeight), flowHeight: flowHeight, colorIndex: SourceFlowColor.index(node.id)))
                y += 48+flowHeight+14
            }
        }
        nodes = placed
        let byID = Dictionary(uniqueKeysWithValues: placed.map { ($0.id,$0) })
        let ordered = graph.links.sorted {
            let a = (byID[$0.from]?.rect.minY ?? 0, byID[$0.to]?.rect.minY ?? 0, $0.from, $0.to)
            let b = (byID[$1.from]?.rect.minY ?? 0, byID[$1.to]?.rect.minY ?? 0, $1.from, $1.to)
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
}
