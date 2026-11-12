import EbbCore
import SwiftUI

struct AgeChartPlot: View {
    let buckets: [AgeBucket]
    var body: some View {
        VStack(spacing: 14) {
            ForEach(Array(buckets.enumerated()), id: \.offset) { index, bucket in
                HStack(spacing: 8) {
                    Text(bucket.label).font(.system(size: 10)).foregroundStyle(EbbTheme.muted).frame(width: 72, alignment: .trailing)
                    GeometryReader { geometry in
                        Capsule().fill(EbbTheme.tide.opacity(0.1))
                        Capsule().fill(EbbTheme.tide.opacity(0.5 + Double(index) * 0.08))
                            .frame(width: geometry.size.width * Double(bucket.bytes) / Double(max(1, buckets.map(\.bytes).max() ?? 1)))
                    }.frame(height: 7)
                    Text(DiskFormat.bytes(bucket.bytes)).font(.system(size: 10)).foregroundStyle(EbbTheme.muted).monospacedDigit().frame(width: 50, alignment: .trailing)
                }.accessibilityElement(children: .combine)
            }
        }.frame(height: 190)
    }
}
