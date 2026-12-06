import EbbCore
import SwiftUI

struct AgeChartPlot: View {
    let buckets: [AgeBucket]
    var expanded = false
    var overviewHeight: CGFloat = 260
    private var maximum: Double { Double(max(1, buckets.map(\.bytes).max() ?? 1)) }

    var body: some View {
        let spacing = expanded ? 30 : min(24, max(0, (overviewHeight - CGFloat(buckets.count) * 26) / CGFloat(max(1, buckets.count - 1))))
        VStack(spacing: spacing) {
            ForEach(Array(buckets.enumerated()), id: \.offset) { index, bucket in
                let empty = bucket.bytes == 0
                HStack(spacing: 12) {
                    Text(bucket.label).font(.system(size: expanded ? 15 : 14))
                        .foregroundStyle(empty ? EbbTheme.muted.opacity(0.6) : EbbTheme.muted)
                        .lineLimit(1).fixedSize(horizontal: true, vertical: false).frame(width: expanded ? 130 : 102, alignment: .trailing)
                    GeometryReader { geometry in
                        if empty {
                            Rectangle().fill(EbbTheme.line)
                                .frame(height: 1)
                                .frame(maxHeight: .infinity, alignment: .center)
                        } else {
                            Capsule().fill(EbbTheme.tide.opacity(0.1))
                            Capsule().fill(EbbTheme.tide.opacity(0.55 + Double(index) * 0.07))
                                .frame(width: max(0, geometry.size.width * Double(bucket.bytes) / maximum))
                        }
                    }.frame(height: expanded ? 14 : 9)
                    Text(DiskFormat.bytes(bucket.bytes)).font(.system(size: expanded ? 15 : 14))
                        .foregroundStyle(empty ? EbbTheme.muted.opacity(0.7) : EbbTheme.ink).monospacedDigit()
                        .lineLimit(1).fixedSize(horizontal: true, vertical: false).frame(minWidth: expanded ? 100 : 76, alignment: .trailing)
                }.frame(height: expanded ? 28 : 26).accessibilityElement(children: .combine)
            }
        }.frame(height: expanded ? nil : overviewHeight, alignment: .top).frame(maxHeight: expanded ? .infinity : nil)
    }
}
