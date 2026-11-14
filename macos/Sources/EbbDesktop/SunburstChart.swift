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
    var showContents: ((String) -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered: DiskChartPart?

    var body: some View {
        GeometryReader { geometry in
            let hole = max(1, min(geometry.size.width, geometry.size.height) / 2 - 18) * 0.34
            let value = hovered.map { unique ? $0.node.unique : $0.node.alloc } ?? (unique ? root.unique : root.alloc)
            ZStack {
                NativeDiskMap(configuration: DiskMapConfiguration(root: root, base: base, mode: .sunburst, unique: unique, age: age, now: now, canGoUp: canGoUp, reduceMotion: reduceMotion), open: open, select: select, inspect: inspect, hover: { hovered = $0 }, escape: escape, showContents: showContents)
                VStack(spacing: 6) {
                    if hole >= 48 {
                        Text(hovered?.node.mapTitle ?? DiskFormat.locationName(base))
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                    VStack(spacing: 0) {
                        Text(DiskFormat.byteNumber(value)).font(.system(size: hole >= 48 ? 25 : 21, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                        Text(DiskFormat.byteUnit(value)).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    if let hovered, hole > 65 { Text("\(Int(100 * Double(unique ? hovered.node.unique : hovered.node.alloc) / Double(max(1, unique ? root.unique : root.alloc))))% of this folder").font(.system(size: 13)).foregroundStyle(.secondary) }
                    else if canGoUp && hole >= 48 { Image(systemName: "arrow.up").font(.system(size: 13)).foregroundStyle(.tertiary) }
                }.frame(width: hole * 1.7).allowsHitTesting(false)
            }
        }.onChange(of: base) { _ in hovered = nil }
    }
}
