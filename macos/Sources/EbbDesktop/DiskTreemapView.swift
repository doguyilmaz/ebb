import EbbCore
import SwiftUI

struct DiskTreemapView: View {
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
            let tiles = NestedTreemapLayout.tiles(root: root, base: base, unique: unique, bounds: CGRect(origin: .zero, size: geometry.size))
            ZStack(alignment: .topLeading) {
                ForEach(tiles) { tile in
                    let part = tile.part
                    let rect = tile.rect
                    let fill = DiskChartColor.fill(part, age: age, now: now)
                    Button { if part.node.kind == 0 { open(part.path) } else if part.node.kind < 3 { inspect(part.path) } } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            if rect.width > 65 && rect.height > 24 {
                                Text(part.node.name).font(EbbTheme.strong(11)).lineLimit(1)
                                if !tile.hasChildren && rect.height > 48 { Text(DiskFormat.bytes(unique ? part.node.unique : part.node.alloc)).font(EbbTheme.body(10)).monospacedDigit() }
                            }
                            Spacer(minLength: 0)
                        }.padding(tile.hasChildren ? 6 : 9).frame(width: rect.width, height: rect.height, alignment: .topLeading)
                            .foregroundStyle(EbbChartInk.color(on: fill, scheme: scheme)).background(fill).clipped()
                    }.buttonStyle(.plain).position(x: rect.midX, y: rect.midY)
                        .accessibilityLabel("\(part.node.name), \(DiskFormat.bytes(unique ? part.node.unique : part.node.alloc))")
                        .help("\(part.node.name) · \(DiskFormat.bytes(unique ? part.node.unique : part.node.alloc))")
                        .contextMenu {
                            if part.node.kind < 3 {
                                Button("Details") { inspect(part.path) }
                                Button("Select for cleanup") { select(part.path) }
                            }
                        }
                }
            }
        }
    }
}
