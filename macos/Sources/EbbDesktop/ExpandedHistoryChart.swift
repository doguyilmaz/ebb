import EbbCore
import SwiftUI

struct ExpandedHistoryChart: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: HistoryState

    init(store: EbbStore) { self.store = store; state = store.historyState }

    var body: some View {
        let snapshots = state.snapshots(in: store.history)
        GeometryReader { geometry in
            VStack(spacing: 20) {
                if snapshots.count > 1 {
                    HistoryScanPairPicker(snapshots: snapshots, from: state.from, to: state.to, state: state).equatable()
                } else if let snapshot = snapshots.first {
                    HStack {
                        Text(DiskFormat.date(snapshot.time)).font(EbbTheme.body.weight(.medium))
                        Spacer()
                        Text("1 scan").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    }
                }
                HistoryTimeline(snapshots: snapshots, from: state.from, to: state.to, state: state, height: max(150, geometry.size.height - 60))
            }
        }.padding(22).background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 13))
    }
}
