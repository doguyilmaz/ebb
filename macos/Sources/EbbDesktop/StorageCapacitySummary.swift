import EbbCore
import SwiftUI

struct StorageCapacitySummary: View {
    let disk: StorageBreakdown
    let showDetails: () -> Void
    private var fraction: Double { min(1, max(0, Double(disk.used) / Double(max(1, disk.capacity)))) }
    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(DiskFormat.bytes(disk.free)).font(.system(size: 23, weight: .medium)).monospacedDigit()
                    Text("available").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                }
                GeometryReader { geometry in
                    Capsule().fill(EbbTheme.tide.opacity(0.24))
                    Capsule().fill(EbbTheme.blue.opacity(0.8)).frame(width: geometry.size.width * fraction)
                }.frame(height: 5).accessibilityHidden(true)
                HStack(spacing: 6) {
                    Text("\(DiskFormat.bytes(disk.used)) used of \(DiskFormat.bytes(disk.capacity))")
                        .foregroundStyle(EbbTheme.secondary).monospacedDigit()
                    if fraction > 0.9 { Text("· Low space").foregroundStyle(EbbTheme.orange) }
                }.font(.system(size: 13)).lineLimit(1)
            }.frame(maxWidth: .infinity)
            Button(action: showDetails) {
                VStack(spacing: 6) {
                    Image(systemName: fraction > 0.9 ? "externaldrive.badge.exclamationmark" : "externaldrive").font(.system(size: 20, weight: .regular))
                    Text("Disk details").font(.system(size: 12, weight: .medium))
                }.foregroundStyle(fraction > 0.9 ? EbbTheme.orange : EbbTheme.tide)
                    .frame(width: 86, height: 60).contentShape(RoundedRectangle(cornerRadius: 10))
            }.buttonStyle(.plain).help("Capacity, scan coverage and access permissions")
        }.accessibilityElement(children: .contain).accessibilityLabel("Your storage")
    }
}
