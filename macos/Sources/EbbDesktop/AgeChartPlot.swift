import EbbCore
import SwiftUI

struct AgeChartPlot: View {
    let buckets: [AgeBucket]
    var expanded = false
    private var maximum: Double { Double(max(1, buckets.map(\.bytes).max() ?? 1)) }

    var body: some View {
        VStack(spacing: expanded ? 30 : 17) {
            ForEach(Array(buckets.enumerated()), id: \.offset) { index, bucket in
                HStack(spacing: 12) {
                    Text(bucket.label).font(.system(size: expanded ? 15 : 13)).foregroundStyle(EbbTheme.muted)
                        .lineLimit(1).fixedSize(horizontal: true, vertical: false).frame(width: expanded ? 130 : 102, alignment: .trailing)
                    GeometryReader { geometry in
                        Capsule().fill(EbbTheme.tide.opacity(0.1))
                        Capsule().fill(EbbTheme.tide.opacity(0.55 + Double(index) * 0.07))
                            .frame(width: max(0, geometry.size.width * Double(bucket.bytes) / maximum))
                    }.frame(height: expanded ? 14 : 9)
                    Text(DiskFormat.bytes(bucket.bytes)).font(.system(size: expanded ? 15 : 13)).foregroundStyle(EbbTheme.ink).monospacedDigit()
                        .lineLimit(1).fixedSize(horizontal: true, vertical: false).frame(minWidth: expanded ? 100 : 76, alignment: .trailing)
                }.frame(height: expanded ? 28 : 24).accessibilityElement(children: .combine)
            }
        }.frame(height: expanded ? nil : 260).frame(maxHeight: expanded ? .infinity : nil)
    }
}
