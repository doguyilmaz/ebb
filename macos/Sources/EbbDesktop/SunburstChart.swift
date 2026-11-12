import EbbCore
import SwiftUI

struct SunburstChart: View {
    let root: DiskNode
    let base: String
    let unique: Bool
    let age: Bool
    let now: Double
    let canGoUp: Bool
    let open: (String) -> Void
    let select: (String) -> Void
    let inspect: (String) -> Void
    @State private var hovered: DiskChartPart?

    var body: some View {
        GeometryReader { geometry in
            let parts = SunburstLayout.parts(root: root, base: base, unique: unique)
            let radius = max(1, min(geometry.size.width, geometry.size.height) / 2 - 8)
            let hole = min(62, radius * 0.3)
            let band = (radius - hole) / CGFloat(max(1, parts.map(\.depth).max() ?? 1))
            ZStack {
                ForEach(parts) { part in
                    let sector = SunburstSector(start: part.start, end: part.end, inner: hole + CGFloat(part.depth - 1) * band, outer: hole + CGFloat(part.depth) * band)
                    Button { if part.node.kind == 0 { open(part.path) } else if part.node.kind < 3 { inspect(part.path) } } label: {
                        sector.fill(DiskChartColor.fill(part, age: age, now: now))
                            .overlay(sector.stroke(EbbTheme.panel, lineWidth: hovered?.id == part.id ? 2.5 : 1))
                            .contentShape(sector)
                    }.buttonStyle(.plain).onHover { hovered = $0 ? part : nil }
                        .help("\(part.node.name) · \(DiskFormat.bytes(unique ? part.node.unique : part.node.alloc))")
                        .accessibilityLabel("\(part.node.name), \(DiskFormat.bytes(unique ? part.node.unique : part.node.alloc))")
                        .contextMenu {
                            if part.node.kind < 3 {
                                Button("Select for cleanup") { select(part.path) }
                                if part.node.kind == 0 { Button("Open folder") { open(part.path) } }
                            }
                        }
                }
                Button {
                    open(URL(fileURLWithPath: base).deletingLastPathComponent().path)
                } label: {
                    VStack(spacing: 5) {
                        Text(hovered?.node.name ?? root.name).font(EbbTheme.strong(12)).lineLimit(1).truncationMode(.middle)
                        Text(DiskFormat.bytes(hovered.map { unique ? $0.node.unique : $0.node.alloc } ?? (unique ? root.unique : root.alloc)))
                            .font(EbbTheme.strong(17)).monospacedDigit()
                        Text(hovered.map { "\($0.node.files.formatted()) files" } ?? (canGoUp ? "Go up" : "Current folder")).font(EbbTheme.body(10)).foregroundStyle(EbbTheme.muted)
                    }.frame(width: hole * 2 - 8, height: hole * 2 - 8).background(EbbTheme.panel).clipShape(Circle())
                }.buttonStyle(.plain).disabled(!canGoUp).accessibilityLabel("Go to parent folder")
            }
        }
    }
}
