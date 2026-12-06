import EbbCore
import SwiftUI

struct StorageCapacitySummary: View {
    let disk: StorageBreakdown?
    let snapshot: Meta
    let readPhase: OverviewReadPhase
    @ObservedObject var state: DiskCapacityState
    let showDetails: () -> Void
    private var current: VolumeCapacity? { state.current(for: snapshot) }
    private var recordedDisk: StorageBreakdown? { disk.flatMap { $0.capacity > 0 ? $0 : nil } }
    private var capacity: UInt64 {
        if let current { return current.capacity }
        if let recordedDisk { return recordedDisk.capacity }
        let (total, overflow) = snapshot.used.addingReportingOverflow(snapshot.free)
        return overflow ? 0 : total
    }
    private var used: UInt64 { current?.used ?? recordedDisk?.used ?? snapshot.used }
    private var free: UInt64 { current?.free ?? recordedDisk?.free ?? snapshot.free }
    private var fraction: Double { min(1, max(0, Double(used) / Double(max(1, capacity)))) }
    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(capacity > 0 ? DiskFormat.bytes(free) : "—").font(EbbTheme.number)
                    Text(capacity > 0 ? (current == nil ? "free on disk at last scan" : "available on disk") : (readPhase == .pending ? "" : "Capacity unavailable"))
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                }
                GeometryReader { geometry in
                    Capsule().fill(EbbTheme.line)
                    Capsule().fill(fraction > 0.9 ? EbbTheme.orange : EbbTheme.tide)
                        .frame(width: geometry.size.width * fraction)
                }.frame(height: 5).accessibilityHidden(true)
                HStack(spacing: 6) {
                    Text(capacity > 0 ? "\(DiskFormat.bytes(used)) used of \(DiskFormat.bytes(capacity))" : (readPhase == .pending ? "" : "No capacity recorded for this scan"))
                        .foregroundStyle(EbbTheme.secondary).monospacedDigit()
                    if fraction > 0.9 { Text(current == nil ? "· Low at scan" : "· Low space").foregroundStyle(EbbTheme.orange) }
                }.font(.system(size: 13)).lineLimit(1)
            }.frame(maxWidth: .infinity)
            Button(action: showDetails) {
                VStack(spacing: 6) {
                    Image(systemName: fraction > 0.9 ? "externaldrive.badge.exclamationmark" : "externaldrive").font(.system(size: 20, weight: .regular))
                    Text("Disk details").font(.system(size: 12, weight: .medium))
                }.foregroundStyle(fraction > 0.9 ? EbbTheme.orange : EbbTheme.tide)
                    .frame(width: 86, height: 60).contentShape(RoundedRectangle(cornerRadius: 10))
            }.buttonStyle(.plain).disabled(disk == nil).help("Capacity, scan coverage and access permissions")
        }.accessibilityElement(children: .contain).accessibilityLabel("Disk capacity")
            .help(current.map { "Capacity checked " + DiskFormat.date($0.checkedAt) + ". File sizes still come from the scan." }
                ?? "Capacity recorded at the last scan: " + DiskFormat.date(snapshot.time) + ". A current reading is unavailable.")
    }
}
