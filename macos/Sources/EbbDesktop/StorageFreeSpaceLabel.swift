import EbbCore
import SwiftUI

struct StorageFreeSpaceLabel: View {
    @ObservedObject var state: DiskCapacityState
    let snapshot: Meta

    var body: some View {
        let current = state.current(for: snapshot)
        Text("\(DiskFormat.bytes(current?.free ?? snapshot.free)) free\(current == nil ? " at scan" : "")")
            .font(EbbTheme.body(12)).monospacedDigit()
            .help(current.map { "Capacity checked " + DiskFormat.date($0.checkedAt) } ?? "Recorded during the scan: " + DiskFormat.date(snapshot.time))
    }
}
