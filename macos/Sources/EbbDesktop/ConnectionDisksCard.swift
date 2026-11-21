import EbbCore
import SwiftUI

struct ConnectionDisksCard: View {
    let disks: [MountedDisk]
    let loaded: Bool
    let connected: Bool
    let failed: Bool
    let busy: Bool
    let scan: (MountedDisk) -> Void

    var body: some View {
        EbbCard(minimumHeight: 218) {
            HStack(spacing: 8) {
                Image(systemName: "externaldrive").foregroundStyle(EbbTheme.tide).accessibilityHidden(true)
                Text("Available disks").font(EbbTheme.heading)
                Spacer()
                Text(loaded ? "\(disks.count) connected" : "—").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
            }
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if loaded {
                        if disks.isEmpty { Text("No disks reported.").foregroundStyle(EbbTheme.secondary) }
                        ForEach(disks) { disk in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(disk.name).font(EbbTheme.body.weight(.medium)).lineLimit(1).help(disk.path)
                                    Text("\(DiskFormat.bytes(disk.free)) free · \(disk.fs)\(disk.readOnly ? " · read only" : "")")
                                        .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(2)
                                }
                                Spacer(minLength: 0)
                                Button("Scan") { scan(disk) }.disabled(busy).fixedSize().accessibilityLabel("Scan \(disk.name)")
                            }
                        }
                    } else {
                        Text(!connected ? "Connect to read available disks." : failed ? "Available disks couldn’t be read." : "Reading available disks…")
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 144)
        }.frame(height: 218)
    }
}
