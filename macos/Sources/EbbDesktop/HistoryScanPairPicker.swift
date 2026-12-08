import EbbCore
import SwiftUI

struct HistoryScanPairPicker: View {
    @ObservedObject var state: HistoryState
    let snapshots: [Meta]

    private var includeSeconds: Bool { DiskFormat.sharesMinute(snapshots.map(\.time)) }
    private var sizes: (from: UInt64, to: UInt64)? {
        guard let from = snapshots.first(where: { $0.id == state.from }),
              let to = snapshots.first(where: { $0.id == state.to }), from.id != to.id else { return nil }
        return (from.scanned, to.scanned)
    }

    var body: some View {
        HStack(spacing: 14) {
            Picker("From", selection: $state.from) {
                ForEach(snapshots.filter { $0.id != state.to }) { Text(label($0)).tag($0.id) }
            }.frame(maxWidth: 260)
            Button { (state.from, state.to) = (state.to, state.from) } label: {
                Image(systemName: "arrow.left.arrow.right").frame(width: 22, height: 22)
            }.buttonStyle(.borderless).disabled(sizes == nil)
                .accessibilityLabel("Swap scans").help("Swap the From and To scans")
            Picker("To", selection: $state.to) {
                ForEach(snapshots.filter { $0.id != state.from }) { Text(label($0)).tag($0.id) }
            }.frame(maxWidth: 260)
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                if let sizes {
                    let grows = sizes.to > sizes.from
                    let shrinks = sizes.to < sizes.from
                    let amount = grows ? sizes.to - sizes.from : sizes.from - sizes.to
                    Text((grows ? "+" : shrinks ? "−" : "") + DiskFormat.bytes(amount))
                        .font(EbbTheme.heading).monospacedDigit()
                        .foregroundStyle(grows ? EbbTheme.warning : shrinks ? EbbTheme.tide : EbbTheme.ink)
                } else { Text("—").font(EbbTheme.heading) }
                Text("Scanned size change").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }.fixedSize().accessibilityElement(children: .combine)
                .help("Difference between the recorded sizes of the two scans.")
        }
    }

    private func label(_ snapshot: Meta) -> String {
        includeSeconds ? DiskFormat.dateWithSeconds(snapshot.time) : DiskFormat.date(snapshot.time)
    }
}
