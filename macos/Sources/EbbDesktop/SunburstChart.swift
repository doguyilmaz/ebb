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
    var escape: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered: DiskChartPart?

    var body: some View {
        GeometryReader { geometry in
            let hole = max(1, min(geometry.size.width, geometry.size.height) / 2 - 18) * 0.34
            ZStack {
                NativeDiskMap(configuration: DiskMapConfiguration(root: root, base: base, mode: .sunburst, unique: unique, age: age, now: now, canGoUp: canGoUp, reduceMotion: reduceMotion), open: open, select: select, inspect: inspect, hover: { hovered = $0 }, escape: escape)
                VStack(spacing: 6) {
                    Text(hovered?.node.name ?? URL(fileURLWithPath: base).lastPathComponent)
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    Text(DiskFormat.bytes(hovered.map { unique ? $0.node.unique : $0.node.alloc } ?? (unique ? root.unique : root.alloc)))
                        .font(.system(size: 25, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    if let hovered { Text("\(Int(100 * Double(unique ? hovered.node.unique : hovered.node.alloc) / Double(max(1, unique ? root.unique : root.alloc))))% of this folder").font(.system(size: 13)).foregroundStyle(.secondary) }
                    else if canGoUp { Image(systemName: "arrow.up").font(.system(size: 13)).foregroundStyle(.tertiary) }
                }.frame(width: hole * 1.7).allowsHitTesting(false)
            }
        }.onChange(of: base) { _ in hovered = nil }
    }
}
