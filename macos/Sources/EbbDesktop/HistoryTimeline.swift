import EbbCore
import SwiftUI

struct HistoryTimeline: View {
    let snapshots: [Meta]
    let from: String
    let to: String
    let pick: (Meta) -> Void
    var height: CGFloat = 195

    var body: some View {
        if #available(macOS 13.0, *) { HistoryChartPlot(snapshots: snapshots, from: from, to: to, pick: pick, height: height) }
        else { LegacyHistoryTimeline(snapshots: snapshots, from: from, to: to, pick: pick, height: height) }
    }
}
