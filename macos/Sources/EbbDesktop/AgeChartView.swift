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
                if #available(macOS 13.0, *) { AgeChartPlot(buckets: buckets) }
                else { LegacyAgePlot(buckets: buckets) }
            } else {
                Text("Age information appears after a scan.").foregroundStyle(EbbTheme.muted).frame(height: 145)
            }
        }.frame(maxWidth: .infinity)
    }
}
