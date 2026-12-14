import SwiftUI

struct CapacityRingView: View {
    let used: UInt64
    let free: UInt64
    let capacity: UInt64
    var diameter: CGFloat = 180
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var fraction: Double { min(1, max(0, Double(used) / Double(max(1, capacity)))) }

    var body: some View {
        ZStack {
            Circle().stroke(EbbTheme.line, lineWidth: 14)
            Circle().trim(from: 0, to: fraction)
                .stroke(AngularGradient(colors: [EbbTheme.tide, EbbTheme.tide.opacity(0.75), EbbTheme.tide],
                                        center: .center), style: StrokeStyle(lineWidth: 14, lineCap: .butt))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 5) {
                Text(DiskFormat.bytes(free)).font(.system(size: diameter * 0.155, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                Text("available").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
            }.padding(20)
        }.padding(10).frame(width: diameter, height: diameter)
            .animation(EbbMotion.morph(reduceMotion: reduceMotion), value: used)
            .accessibilityElement(children: .ignore).accessibilityLabel("Disk space")
            .accessibilityValue("\(DiskFormat.bytes(used)) used, \(DiskFormat.bytes(free)) available of \(DiskFormat.bytes(capacity))")
    }
}
