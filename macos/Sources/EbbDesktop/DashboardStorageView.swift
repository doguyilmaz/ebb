import EbbCore
import SwiftUI

struct DashboardStorageView: View {
    @ObservedObject var store: EbbStore
    let disk: StorageBreakdown
    let snapshot: Meta

    var body: some View {
        EbbCard {
            HStack {
                Label("Volume capacity", systemImage: "internaldrive").font(.system(size: 13, weight: .semibold))
                Spacer()
                if Double(disk.free) / Double(max(1, disk.capacity)) < 0.1 {
                    Label("Running low", systemImage: "exclamationmark.circle.fill").font(.system(size: 11, weight: .medium)).foregroundStyle(EbbTheme.warning)
                }
            }
            HStack(spacing: 25) {
                CapacityRingView(used: disk.used, free: disk.free, capacity: disk.capacity)
                VStack(spacing: 13) {
                    fact("Used", value: DiskFormat.bytes(disk.used), color: EbbTheme.blue)
                    fact("Capacity", value: DiskFormat.bytes(disk.capacity), color: EbbTheme.control)
                    Divider().opacity(0.5)
                    fact("Visible in this scan", value: DiskFormat.bytes(disk.scanned), color: EbbTheme.violet)
                    fact("Files / folders", value: "\(snapshot.files.formatted()) / \(snapshot.dirs.formatted())", color: EbbTheme.control)
                    if disk.notVisible > 0 { fact("Not visible", value: DiskFormat.bytes(disk.notVisible), color: EbbTheme.warning) }
                }
            }
            HStack {
                if !disk.fullDiskAccess {
                    Button { store.openPrivacySettings() } label: { Label("Full Disk Access", systemImage: "lock.open") }
                        .buttonStyle(.borderless).font(.system(size: 11)).foregroundStyle(EbbTheme.muted)
                } else { Label("Protected folders included", systemImage: "checkmark.shield").font(.system(size: 11)).foregroundStyle(EbbTheme.muted) }
                Spacer()
                Button { Task { await store.openFolder(snapshot.root) } } label: { Label("Explore", systemImage: "arrow.up.right") }
                    .buttonStyle(.borderless).font(.system(size: 12, weight: .medium)).foregroundStyle(EbbTheme.blue)
            }
        }
    }

    private func fact(_ title: String, value: String, color: Color) -> some View {
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(title).font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
            Spacer(minLength: 10)
            Text(value).font(.system(size: 12, weight: .medium)).monospacedDigit()
        }
    }
}
