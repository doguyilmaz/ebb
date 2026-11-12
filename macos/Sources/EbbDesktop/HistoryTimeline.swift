import EbbCore
import SwiftUI

struct HistoryTimeline: View {
    let snapshots: [Meta]
    let from: String
    let to: String
    let pick: (Meta) -> Void

    var body: some View {
        if #available(macOS 13.0, *) { HistoryChartPlot(snapshots: snapshots, from: from, to: to, pick: pick) }
        else { LegacyHistoryTimeline(snapshots: snapshots, from: from, to: to, pick: pick) }
    }
}
