import EbbCore
import SwiftUI

struct AppsStorageSummary: View {
    let apps: [InstalledApp]
    private var binaries: UInt64 { apps.reduce(0) { $0 + $1.bytes } }
    private var library: UInt64 { apps.reduce(0) { $0 + $1.leftoverBytes } }

    var body: some View {
        HStack(spacing: 24) {
            metric("App bundles", value: binaries, color: EbbTheme.tide)
            metric("Library data", value: library, color: EbbTheme.secondary)
            Spacer(minLength: 10)
            VStack(alignment: .trailing, spacing: 7) {
                Text("Combined footprint").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                HStack(spacing: 3) {
                    let fraction = Double(binaries) / Double(max(1, binaries + library))
                    Capsule().fill(EbbTheme.tide).frame(width: 170 * fraction)
                    Capsule().fill(EbbTheme.secondary).frame(width: 170 * (1 - fraction))
                }.frame(height: 6)
                Text(DiskFormat.bytes(binaries + library)).font(.system(size: 13, weight: .medium)).monospacedDigit()
            }
        }.padding(17).frame(maxWidth: .infinity, alignment: .leading).background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 12))
    }

    private func metric(_ title: String, value: UInt64, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) { Circle().fill(color).frame(width: 6, height: 6); Text(title).font(.system(size: 13)).foregroundStyle(EbbTheme.muted) }
            Text(DiskFormat.bytes(value)).font(EbbTheme.number(23)).monospacedDigit()
        }.frame(minWidth: 170, alignment: .leading)
    }
}
