import EbbCore
import SwiftUI

struct AgeChartView: View {
    let buckets: [AgeBucket]
    var expanded = false
    var expand: (() -> Void)? = nil
    var overviewHeight: CGFloat = 368
    private var total: UInt64 { buckets.reduce(0) { $0 + $1.bytes } }
    private var old: UInt64 { buckets.filter { $0.days == 0 || $0.days > 365 }.reduce(0) { $0 + $1.bytes } }

    var body: some View {
        EbbCard(minimumHeight: expanded ? nil : overviewHeight) {
            HStack {
                Text("How old the data is").font(EbbTheme.strong(15))
                Spacer()
                if let expand { ChartExpandButton(chart: .ages, expand: expand) }
            }
            if total > 0 {
                Text("\(Int(Double(old) / Double(total) * 100))% has not changed in over a year")
                    .font(EbbTheme.body(12)).foregroundStyle(EbbTheme.secondary)
                AgeChartPlot(buckets: buckets, expanded: expanded, overviewHeight: overviewHeight - 104)
            } else {
                Text("No allocated file data to compare in this scan.").foregroundStyle(EbbTheme.muted).frame(height: 145)
            }
        }.frame(maxWidth: .infinity)
    }
}
