import EbbCore
import SwiftUI

struct AgeChartView: View {
    let buckets: [AgeBucket]
    private var total: UInt64 { buckets.reduce(0) { $0 + $1.bytes } }
    private var old: UInt64 { buckets.filter { $0.days == 0 || $0.days > 365 }.reduce(0) { $0 + $1.bytes } }

    var body: some View {
        EbbCard {
            Text("How old the data is").font(EbbTheme.strong(15))
            if total > 0 {
                Text("\(Int(Double(old) / Double(total) * 100))% has not changed in over a year")
                    .font(EbbTheme.body(12)).foregroundStyle(EbbTheme.secondary)
                GeometryReader { geometry in
                    HStack(alignment: .bottom, spacing: 12) {
                        ForEach(Array(buckets.enumerated()), id: \.offset) { index, bucket in
                            VStack(spacing: 6) {
                                Spacer(minLength: 0)
                                Text(DiskFormat.bytes(bucket.bytes)).font(EbbTheme.body(9)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                                Rectangle().fill(EbbTheme.tide.opacity(0.26 + 0.74 * Double(index) / Double(max(1, buckets.count - 1))))
                                    .frame(height: max(1, geometry.size.height * 0.7 * Double(bucket.bytes) / Double(max(1, buckets.map(\.bytes).max() ?? 1))))
                                Text(bucket.label).font(EbbTheme.body(9)).foregroundStyle(EbbTheme.muted).lineLimit(2).frame(height: 24, alignment: .top)
                            }.frame(maxWidth: .infinity)
                                .help("\(bucket.label): \(DiskFormat.bytes(bucket.bytes))")
                        }
                    }
                }.frame(height: 145)
            } else {
                Text("Age information appears after a scan.").foregroundStyle(EbbTheme.muted).frame(height: 145)
            }
        }.frame(maxWidth: .infinity)
    }
}
