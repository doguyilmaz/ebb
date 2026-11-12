import EbbCore
import SwiftUI

struct SourceFlowView: View {
    let graph: SourceGraph
    let open: (String) -> Void

    var body: some View {
        GeometryReader { geometry in
            let columns = (0..<3).map { column in graph.nodes.filter { $0.column == column }.sorted { $0.bytes > $1.bytes } }
            let maxRows = max(1, columns.map(\.count).max() ?? 1)
            let step = min(58, (geometry.size.height - 38) / CGFloat(maxRows))
            let labelWidth = min(190, geometry.size.width * 0.24)
            let xPositions: [CGFloat] = [0, (geometry.size.width - labelWidth) / 2, geometry.size.width - labelWidth]
            let positions = Dictionary(uniqueKeysWithValues: columns.enumerated().flatMap { column, nodes in
                nodes.enumerated().map { index, node in (node.id, CGPoint(x: xPositions[column], y: 34 + CGFloat(index) * step)) }
            })
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for link in graph.links {
                        guard let start = positions[link.from], let end = positions[link.to] else { continue }
                        let from = CGPoint(x: start.x + labelWidth, y: start.y + 14)
                        let to = CGPoint(x: end.x, y: end.y + 14)
                        var path = Path()
                        path.move(to: from)
                        path.addCurve(to: to, control1: CGPoint(x: from.x + (to.x - from.x) * 0.5, y: from.y), control2: CGPoint(x: to.x - (to.x - from.x) * 0.5, y: to.y))
                        let index = max(0, columns[0].firstIndex(where: { $0.id == link.from }) ?? columns[1].firstIndex(where: { $0.id == link.from }) ?? 0)
                        context.stroke(path, with: .color(EbbTheme.palette[index % 8].opacity(0.28)), style: StrokeStyle(lineWidth: max(1, min(24, Double(link.bytes) / Double(max(1, graph.total)) * 100)), lineCap: .butt))
                    }
                }
                ForEach(0..<3, id: \.self) { column in
                    Text(["Places", "Owners", "Kinds"][column]).font(EbbTheme.strong(11)).foregroundStyle(EbbTheme.muted).position(x: xPositions[column] + labelWidth / 2, y: 10)
                    ForEach(Array(columns[column].enumerated()), id: \.element.id) { index, node in
                        Button { if let path = node.path, !path.isEmpty { open(path) } } label: {
                            HStack(spacing: 7) {
                                RoundedRectangle(cornerRadius: 2).fill(EbbTheme.palette[index % 8]).frame(width: 4, height: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(column == 2 ? EbbCategory.title(node.label) : node.label).font(EbbTheme.strong(11)).lineLimit(1)
                                    Text(DiskFormat.bytes(node.bytes)).font(EbbTheme.body(10)).foregroundStyle(EbbTheme.muted)
                                }
                                Spacer(minLength: 0)
                            }.padding(.horizontal, 7).frame(width: labelWidth, height: 32).background(EbbTheme.panel)
                        }.buttonStyle(.plain).position(x: xPositions[column] + labelWidth / 2, y: (positions[node.id]?.y ?? 0) + 14)
                            .help("\(node.label), \(DiskFormat.bytes(node.bytes))")
                    }
                }
            }
        }
    }
}
