import EbbCore
import SwiftUI

struct AgeChartPlot: View {
    let buckets: [AgeBucket]
    var expanded = false
    var body: some View {
        VStack(spacing: expanded ? 34 : 14) {
            ForEach(Array(buckets.enumerated()), id: \.offset) { index, bucket in
                HStack(spacing: 8) {
                    Text(bucket.label).font(.system(size: expanded ? 13 : 10)).foregroundStyle(EbbTheme.muted).frame(width: expanded ? 110 : 72, alignment: .trailing)
                    GeometryReader { geometry in
                        Capsule().fill(EbbTheme.tide.opacity(0.1))
                        Capsule().fill(EbbTheme.tide.opacity(0.5 + Double(index) * 0.08))
                            .frame(width: geometry.size.width * Double(bucket.bytes) / Double(max(1, buckets.map(\.bytes).max() ?? 1)))
                    }.frame(height: expanded ? 13 : 7)
                    Text(DiskFormat.bytes(bucket.bytes)).font(.system(size: expanded ? 13 : 10)).foregroundStyle(EbbTheme.muted).monospacedDigit().frame(width: expanded ? 90 : 50, alignment: .trailing)
                }.accessibilityElement(children: .combine)
            }
        }.frame(height: expanded ? nil : 190).frame(maxHeight: expanded ? .infinity : nil)
    }
}
