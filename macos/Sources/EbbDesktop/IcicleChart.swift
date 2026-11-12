import EbbCore
import SwiftUI

struct IcicleChart: View {
    let root: DiskNode
    let base: String
    let unique: Bool
    let age: Bool
    let now: Double
    let open: (String) -> Void
    let select: (String) -> Void
    let inspect: (String) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geometry in
            let parts = SunburstLayout.parts(root: root, base: base, unique: unique)
            let width = geometry.size.width / CGFloat(max(1, parts.map(\.depth).max() ?? 1))
            ZStack(alignment: .topLeading) {
                ForEach(parts) { part in
                    let y = (part.start + .pi / 2) / (.pi * 2) * geometry.size.height
                    let height = (part.end - part.start) / (.pi * 2) * geometry.size.height
                    Button { if part.node.kind == 0 { open(part.path) } else if part.node.kind < 3 { inspect(part.path) } } label: {
                        HStack {
                            if height > 22 { Text(part.node.name).font(EbbTheme.body(11)).lineLimit(1) }
                            Spacer(minLength: 0)
                        }.padding(.horizontal, 8).frame(width: max(0, width - 2), height: max(0, height - 1))
                            .foregroundStyle(EbbChartInk.color(on: DiskChartColor.fill(part, age: age, now: now), scheme: scheme)).background(DiskChartColor.fill(part, age: age, now: now)).clipped()
                    }.buttonStyle(.plain).position(x: CGFloat(part.depth - 1) * width + width / 2, y: y + height / 2)
                        .help("\(part.node.name), \(DiskFormat.bytes(unique ? part.node.unique : part.node.alloc))")
                        .contextMenu { if part.node.kind < 3 { Button("Select for cleanup") { select(part.path) } } }
                }
            }
        }
    }
}
