import EbbCore
import SwiftUI

struct DashboardStorageView: View {
    @ObservedObject var store: EbbStore
    let disk: StorageBreakdown
    let snapshot: Meta
    var expanded = false

    var body: some View {
        EbbCard(minimumHeight: expanded ? nil : 320) {
            HStack {
                Label(expanded ? "Space on this volume" : "Volume capacity", systemImage: "internaldrive").font(.system(size: 13, weight: .semibold))
                Spacer()
                if !expanded { ChartExpandButton(chart: .capacity) { store.expandedChart = .capacity } }
                if Double(disk.free) / Double(max(1, disk.capacity)) < 0.1 {
                    Label("Running low", systemImage: "exclamationmark.circle.fill").font(.system(size: 13, weight: .medium)).foregroundStyle(EbbTheme.warning)
                }
            }
            if expanded { Spacer(minLength: 20) }
            HStack(spacing: expanded ? 55 : 25) {
                CapacityRingView(used: disk.used, free: disk.free, capacity: disk.capacity, diameter: expanded ? 300 : 200)
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 22) {
                    fact("Used", value: DiskFormat.bytes(disk.used), color: EbbTheme.blue)
                    fact("Capacity", value: DiskFormat.bytes(disk.capacity), color: EbbTheme.control)
                    fact("Visible in this scan", value: DiskFormat.bytes(disk.scanned), color: EbbTheme.violet)
                    fact("Files / folders", value: "\(snapshot.files.formatted()) / \(snapshot.dirs.formatted())", color: EbbTheme.control)
                    if disk.notVisible > 0 { fact("Not visible", value: DiskFormat.bytes(disk.notVisible), color: EbbTheme.warning) }
                }
            }
            if expanded { Spacer(minLength: 20) }
            HStack {
                if !disk.fullDiskAccess {
                    Button { store.openPrivacySettings() } label: { Label("Full Disk Access", systemImage: "lock.open") }
                        .buttonStyle(.borderless).font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                } else { Label("Protected folders included", systemImage: "checkmark.shield").font(.system(size: 13)).foregroundStyle(EbbTheme.muted) }
                Spacer()
                Button { Task { await store.openFolder(snapshot.root) } } label: { Label("Explore", systemImage: "arrow.up.right") }
                    .buttonStyle(.borderless).font(.system(size: 13, weight: .medium)).foregroundStyle(EbbTheme.blue)
            }
        }
    }

    private func fact(_ title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(title).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1)
            }
            Text(value).font(.system(size: expanded ? 22 : 18, weight: .semibold)).monospacedDigit().lineLimit(1).fixedSize(horizontal: true, vertical: false)
        }
    }
}
