import EbbCore
import SwiftUI

struct DashboardStorageView: View {
    @ObservedObject var store: EbbStore
    let disk: StorageBreakdown
    let snapshot: Meta
    var expanded = false
    @ObservedObject private var capacityState: DiskCapacityState

    init(store: EbbStore, disk: StorageBreakdown, snapshot: Meta, expanded: Bool = false) {
        self.store = store; self.disk = disk; self.snapshot = snapshot; self.expanded = expanded
        capacityState = store.capacityState
    }

    private var current: VolumeCapacity? { capacityState.current(for: snapshot) }
    private var free: UInt64 { current?.free ?? disk.free }
    private var used: UInt64 { current?.used ?? disk.used }
    private var capacity: UInt64 { current?.capacity ?? disk.capacity }

    var body: some View {
        Group {
            if expanded { EbbCard { content } }
            else { content.padding(20).frame(maxWidth: .infinity, minHeight: 260) }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: expanded ? 10 : 20) {
            HStack {
                Text(expanded ? "Disk details" : "Your storage").font(EbbTheme.heading)
                Spacer()
                Text(current.map { "Capacity checked " + DiskFormat.date($0.checkedAt) } ?? "Capacity at last scan")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
            }
            if expanded {
                if store.overviewPhase(.map) == .ready,
                   let mosaic = StorageMosaic(snapshot: snapshot, slice: store.overviewSlice) {
                    ScanMosaicView(mosaic: mosaic).id(snapshot.id)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: expanded ? 50 : 36) {
                if !expanded { Spacer(minLength: 0) }
                CapacityRingView(used: used, free: free, capacity: capacity, diameter: expanded ? 260 : 184)
                VStack(alignment: .leading, spacing: expanded ? 12 : 18) {
                    HStack(spacing: 32) {
                        fact("Used", value: DiskFormat.bytes(used))
                        fact("Disk size", value: DiskFormat.bytes(capacity))
                    }
                    if Double(free) / Double(max(1, capacity)) < 0.1 {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "exclamationmark.circle").frame(width: 14, alignment: .center).accessibilityHidden(true)
                            Text(current == nil ? "Space was low at the last scan" : "Space is getting low")
                        }.font(.system(size: 13)).foregroundStyle(EbbTheme.warning)
                    }
                    if !expanded {
                        Text("\(snapshot.files.formatted()) files in this scan").font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                        Button("Disk details") { store.expandedChart = .capacity }
                            .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).font(.system(size: 13, weight: .medium))
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                if expanded {
                    WorkspaceDivider(axis: .vertical).frame(height: 162)
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Scan coverage · " + DiskFormat.date(snapshot.time))
                            .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        fact("Included in the scan", value: DiskFormat.bytes(disk.scanned))
                        if disk.notVisible > 0 { fact("Outside the visible scan", value: DiskFormat.bytes(disk.notVisible)) }
                        Text("\(snapshot.files.formatted()) files in this scan · \(snapshot.dirs.formatted()) folders")
                            .font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                        if disk.fullDiskAccess {
                            Label("Protected folders included", systemImage: "checkmark.shield")
                                .font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                        } else {
                            Button("Include protected folders…") { store.openPrivacySettings() }
                                .buttonStyle(.borderless)
                                .help("macOS permissions may keep some folders outside the scan.")
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if expanded { Spacer(minLength: 0) }
        }
    }

    private func fact(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
            Text(value).font(.system(size: expanded ? 24 : 22, weight: .medium)).monospacedDigit().lineLimit(1)
        }
    }
}
