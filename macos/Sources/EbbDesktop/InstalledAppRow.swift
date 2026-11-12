import EbbCore
import SwiftUI

struct InstalledAppRow: View {
    let app: InstalledApp
    let running: Bool

    var body: some View {
        HStack(spacing: 12) {
            InstalledAppIcon(path: app.path, name: app.name)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(app.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    if running { Circle().fill(EbbTheme.green).frame(width: 6, height: 6).accessibilityLabel("Running") }
                }
                HStack(spacing: 6) {
                    Text(DiskFormat.bytes(app.bytes + app.leftoverBytes)).monospacedDigit()
                    if app.apple { Text("· Apple") }
                }.font(.system(size: 13)).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.vertical, 10).contentShape(Rectangle())
            .accessibilityElement(children: .combine)
    }
}
