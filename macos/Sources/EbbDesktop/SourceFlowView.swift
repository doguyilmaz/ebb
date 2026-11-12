import EbbCore
import SwiftUI

struct SourceFlowView: View {
    let graph: SourceGraph
    let open: (String) -> Void
    @State private var hovered: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let layout = SourceFlowLayout(graph: graph, size: geometry.size)
            ZStack(alignment: .topLeading) {
                Canvas(rendersAsynchronously: true) { context, _ in
                    for ribbon in layout.ribbons {
                        let active = hovered == nil || hovered == ribbon.from || hovered == ribbon.to
                        let color = EbbTheme.palette[ribbon.colorIndex % 8]
                        context.fill(ribbon.path, with: .linearGradient(Gradient(colors: [color.opacity(active ? 0.38 : 0.12), color.opacity(active ? 0.25 : 0.08)]), startPoint: ribbon.start, endPoint: ribbon.end))
                    }
                }.accessibilityHidden(true)
                ForEach(layout.nodes) { placement in
                    let node = placement.node
                    Group {
                        if let path = node.path, !path.isEmpty {
                            Button { open(path) } label: { nodeContent(placement) }.buttonStyle(.plain)
                        } else { nodeContent(placement) }
                    }.position(x: placement.rect.midX, y: placement.rect.midY)
                        .onHover { hovered = $0 ? node.id : nil }
                        .help("\(node.label) · \(DiskFormat.bytes(node.bytes))" + (node.path.map { " · " + $0 } ?? ""))
                        .accessibilityLabel("\(node.column == 2 ? EbbCategory.title(node.label) : node.label), \(DiskFormat.bytes(node.bytes))")
                }
                ForEach(0..<3, id: \.self) { column in
                    if let item = layout.nodes.first(where: { $0.node.column == column }) {
                        Text(["Places", "Owners", "Kinds"][column]).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                            .position(x: item.rect.midX, y: 10)
                    }
                }
            }.animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovered)
        }
    }
    private func nodeContent(_ placement: FlowNodePlacement) -> some View {
        let node = placement.node
        return HStack(spacing: 10) {
            Capsule().fill(EbbTheme.palette[placement.colorIndex % 8]).frame(width: 3, height: max(12, placement.flowHeight))
            VStack(alignment: .leading, spacing: 4) {
                Text(node.column == 2 ? EbbCategory.title(node.label) : node.label).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Text(DiskFormat.bytes(node.bytes)).font(.system(size: 13)).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer(minLength: 0)
            if node.path != nil { Image(systemName: "arrow.up.right").font(.system(size: 12)).foregroundStyle(EbbTheme.muted).accessibilityHidden(true) }
        }.padding(.horizontal, 8).frame(width: placement.rect.width, height: placement.rect.height)
            .background(hovered == node.id ? EbbTheme.selected : EbbTheme.panel, in: RoundedRectangle(cornerRadius: 6))
    }

}
