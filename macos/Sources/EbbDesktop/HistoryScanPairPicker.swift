import EbbCore
import SwiftUI

struct HistoryScanPairPicker: View {
    @Binding var from: String
    @Binding var to: String
    let snapshots: [Meta]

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
                HistoryScanMenu(title: "From", choices: choices.filter { $0.id != to }, selection: $from)
            }.frame(maxWidth: 260)
            Button { (from, to) = (to, from) } label: {
                Image(systemName: "arrow.left.arrow.right").frame(width: 22, height: 22)
            }.buttonStyle(.borderless).disabled(sizes == nil)
                .accessibilityLabel("Swap scans").help("Swap the From and To scans")
            HStack(spacing: 6) {
                Text("To")
                HistoryScanMenu(title: "To", choices: choices.filter { $0.id != from }, selection: $to)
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
