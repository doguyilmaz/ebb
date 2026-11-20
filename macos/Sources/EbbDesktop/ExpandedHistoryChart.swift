import EbbCore
import SwiftUI

struct ExpandedHistoryChart: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: HistoryState

    init(store: EbbStore) { self.store = store; state = store.historyState }
    private var snapshots: [Meta] { state.snapshots(in: store.history) }
    private var includeSeconds: Bool { DiskFormat.sharesMinute(snapshots.map(\.time)) }
    private func snapshotLabel(_ snapshot: Meta) -> String { includeSeconds ? DiskFormat.dateWithSeconds(snapshot.time) : DiskFormat.date(snapshot.time) }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 20) {
                HStack(spacing: 20) {
                    if snapshots.count > 1 {
                    Picker("From", selection: $state.from) {
                        ForEach(snapshots.filter { $0.id != state.to }) { Text(snapshotLabel($0)).tag($0.id) }
                    }.frame(maxWidth: 300)
                    Picker("To", selection: $state.to) {
                        ForEach(snapshots.filter { $0.id != state.from }) { Text(snapshotLabel($0)).tag($0.id) }
                    }.frame(maxWidth: 300)
                    } else if let snapshot = snapshots.first {
                        Text(DiskFormat.date(snapshot.time)).font(.system(size: 14, weight: .medium))
                    }
                    Spacer()
                    Text("\(snapshots.count) \(snapshots.count == 1 ? "scan" : "scans")").font(.callout).foregroundStyle(EbbTheme.muted)
                }
                HistoryTimeline(snapshots: snapshots, from: state.from, to: state.to, pick: { state.pick($0, in: snapshots) }, height: max(150, geometry.size.height - 60))
            }
        }.padding(22).background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 13))
    }
}
