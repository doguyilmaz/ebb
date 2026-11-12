import EbbCore
import SwiftUI

struct ExpandedHistoryChart: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: HistoryState

    init(store: EbbStore) { self.store = store; state = store.historyState }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 20) {
                HStack(spacing: 20) {
                    Picker("From", selection: $state.from) {
                        ForEach(store.history.filter { $0.id != state.to }) { Text(DiskFormat.date($0.time)).tag($0.id) }
                    }.frame(maxWidth: 300)
                    Picker("To", selection: $state.to) {
                        ForEach(store.history.filter { $0.id != state.from }) { Text(DiskFormat.date($0.time)).tag($0.id) }
                    }.frame(maxWidth: 300)
                    Spacer()
                    Text("\(store.history.count) scans").font(.callout).foregroundStyle(EbbTheme.muted)
                }
                HistoryTimeline(snapshots: store.history, from: state.from, to: state.to, pick: { state.pick($0, in: store.history) }, height: max(150, geometry.size.height - 60))
            }
        }.padding(22).background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 13))
    }
}
