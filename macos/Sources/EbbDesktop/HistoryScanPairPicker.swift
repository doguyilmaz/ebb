import EbbCore
import SwiftUI

struct HistoryScanPairPicker: View, Equatable {
    let snapshots: [Meta]
    let from: String
    let to: String
    let state: HistoryState

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.state === rhs.state && lhs.from == rhs.from && lhs.to == rhs.to && lhs.snapshots == rhs.snapshots
    }

    private var sizes: (from: UInt64, to: UInt64)? {
        guard let from = snapshots.first(where: { $0.id == self.from }),
              let to = snapshots.first(where: { $0.id == self.to }), from.id != to.id else { return nil }
        return (from.scanned, to.scanned)
    }

    var body: some View {
        let choices = HistoryScanDates(snapshots).entries
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                Text("From")
                HistoryScanMenu(title: "From", choices: choices.filter { $0.id != to }, selection: Binding(get: { state.from }, set: { state.from = $0 }))
            }.frame(maxWidth: 260)
            Button { (state.from, state.to) = (state.to, state.from) } label: {
                Image(systemName: "arrow.left.arrow.right").frame(width: 22, height: 22)
            }.buttonStyle(.borderless).disabled(sizes == nil)
                .accessibilityLabel("Swap scans").help("Swap the From and To scans")
            HStack(spacing: 6) {
                Text("To")
                HistoryScanMenu(title: "To", choices: choices.filter { $0.id != from }, selection: Binding(get: { state.to }, set: { state.to = $0 }))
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
}
