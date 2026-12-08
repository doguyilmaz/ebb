import EbbCore
import SwiftUI

struct LegacyHistoryTimeline: View {
    let snapshots: [Meta]
    let from: String
    let to: String
    let pick: (Meta) -> Void
    var height: CGFloat = 195

    var body: some View {
        let ordered = Array(snapshots.reversed())
        let maxValue = Double(max(1, ordered.map(\.scanned).max() ?? 1))
        VStack {
            GeometryReader { geometry in
                let width = max(1, geometry.size.width - 28)
                let height = geometry.size.height - 32
                let points = ordered.enumerated().map { index, snapshot in
                    CGPoint(x: 14 + width * Double(index) / Double(max(1, ordered.count - 1)), y: 14 + height * (1 - Double(snapshot.scanned) / maxValue))
                }
                Path { path in
                    for (index, point) in points.enumerated() {
                        if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                }.stroke(EbbTheme.tide, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                ForEach(Array(ordered.enumerated()), id: \.element.id) { index, snapshot in
                    let selected = snapshot.id == from || snapshot.id == to
                    Button { pick(snapshot) } label: {
                        Circle().fill(snapshot.id == from ? EbbTheme.ink : snapshot.id == to ? EbbTheme.tide : EbbTheme.tide.opacity(0.5))
                            .frame(width: selected ? 10 : 6, height: selected ? 10 : 6)
                            .frame(width: 28, height: 28).contentShape(Rectangle())
                    }.buttonStyle(.plain).position(points[index])
                        .help("\(DiskFormat.date(snapshot.time)) · \(DiskFormat.bytes(snapshot.scanned)) · \(snapshot.root)")
                        .accessibilityLabel("Scan \(DiskFormat.date(snapshot.time)), \(DiskFormat.bytes(snapshot.scanned))")
                        .accessibilityValue(snapshot.id == from ? "From" : snapshot.id == to ? "To" : "")
                }
            }.frame(height: max(80, height - 32))
            HStack {
                Text(ordered.first.map { DiskFormat.date($0.time) } ?? "")
                Spacer()
                Text(ordered.last.map { DiskFormat.date($0.time) } ?? "")
            }.font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
        }
    }
}
