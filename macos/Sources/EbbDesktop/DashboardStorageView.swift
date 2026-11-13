import EbbCore
import SwiftUI

struct DashboardStorageView: View {
    @ObservedObject var store: EbbStore
    let disk: StorageBreakdown
    let snapshot: Meta
    var expanded = false

    var body: some View {
        Group {
            if expanded { EbbCard { content } }
            else { content.padding(20).frame(maxWidth: .infinity, minHeight: 260) }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text(expanded ? "Disk details" : "Your storage").font(.system(size: 16, weight: .semibold))
                Spacer()
            }
            if expanded { Spacer(minLength: 20) }
            HStack(spacing: expanded ? 50 : 36) {
                if !expanded { Spacer(minLength: 0) }
                CapacityRingView(used: disk.used, free: disk.free, capacity: disk.capacity, diameter: expanded ? 300 : 184)
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 32) {
                        fact("Used", value: DiskFormat.bytes(disk.used))
                        fact("Disk size", value: DiskFormat.bytes(disk.capacity))
                    }
                    Text("\(snapshot.files.formatted()) files in this scan").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                    if Double(disk.free) / Double(max(1, disk.capacity)) < 0.1 {
                        Label("Space is getting low", systemImage: "exclamationmark.circle").font(.system(size: 13)).foregroundStyle(EbbTheme.warning)
                    }
                    if expanded {
                        fact("Included in the scan", value: DiskFormat.bytes(disk.scanned))
                        if disk.notVisible > 0 { fact("Outside the visible scan", value: DiskFormat.bytes(disk.notVisible)) }
                        Text("\(snapshot.dirs.formatted()) folders").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                    } else {
                        Button("Disk details") { store.expandedChart = .capacity }
                            .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).font(.system(size: 13, weight: .medium))
                    }
                }
                Spacer(minLength: 0)
            }
            if expanded {
                Spacer(minLength: 20)
                if !disk.fullDiskAccess {
                    Button("Include protected folders…") { store.openPrivacySettings() }.buttonStyle(.borderless)
                    Text("macOS permissions may keep some folders outside the scan.").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                } else { Label("Protected folders included", systemImage: "checkmark.shield").font(.system(size: 13)).foregroundStyle(EbbTheme.muted) }
            }
        }
    }

    private func fact(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
            Text(value).font(.system(size: expanded ? 24 : 22, weight: .medium)).monospacedDigit().lineLimit(1)
        }
    }
}
