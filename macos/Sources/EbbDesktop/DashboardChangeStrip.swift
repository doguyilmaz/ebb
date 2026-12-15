import EbbCore
import SwiftUI

struct DashboardChanges {
    let largest: Change?
    let smallest: Change?

    init(snapshot: Meta, previous: Meta?, comparison: DiffResponse?) {
        var up: Change?, down: Change?
        if let previous, let comparison, comparison.to == snapshot, comparison.from == previous,
           HistoryScanSource(snapshot).contains(previous), ScanComparisonCoverage(from: previous, to: snapshot) == nil {
            let source = HistoryScanSource(snapshot)
            for row in comparison.changes where source.containsFolder(row.path) {
                if row.delta > (up?.delta ?? 0) { up = row }
                if row.delta < (down?.delta ?? 0) { down = row }
            }
        }
        largest = up
        smallest = down
    }
}

struct DashboardChangeStrip: View {
    let changes: DashboardChanges
    let open: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            if let up = changes.largest { item(up) }
            if let down = changes.smallest { item(down) }
        }
    }

    private func item(_ change: Change) -> some View {
        let growth = change.delta > 0
        let color = growth ? EbbTheme.warning : EbbTheme.tide
        let bytes = DiskFormat.bytes(change.delta.magnitude)
        return Button(action: open) {
            HStack(spacing: 7) {
                Image(systemName: growth ? "arrow.up.right" : "arrow.down.right")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(color)
                    .frame(width: 20, height: 20).background(color.opacity(0.11), in: Circle())
                Text(verbatim: (change.path as NSString).lastPathComponent)
                    .lineLimit(1).truncationMode(.middle).foregroundStyle(EbbTheme.ink)
                Text((growth ? "+" : "−") + bytes).monospacedDigit().foregroundStyle(color).fixedSize()
            }
            .font(EbbTheme.caption.weight(.medium))
            .frame(maxWidth: 228, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(change.path + (growth ? " grew by " : " shrank by ") + bytes)
        .help(change.path + " · " + DiskFormat.bytes(change.before) + " → " + DiskFormat.bytes(change.after))
    }
}
