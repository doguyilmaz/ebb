import EbbCore
import SwiftUI

struct ConnectionDisksCard: View {
    let disks: [MountedDisk]
    let loaded: Bool
    let connected: Bool
    let failed: Bool
    let busy: Bool
    let refreshing: Bool
    let canScan: (MountedDisk) -> Bool
    let refresh: () -> Void
    let scan: (MountedDisk) -> Void

    var body: some View {
        EbbCard(minimumHeight: 218) {
            HStack(spacing: 8) {
                Image(systemName: "externaldrive").foregroundStyle(EbbTheme.tide).accessibilityHidden(true)
                Text("Available disks").font(EbbTheme.heading)
                Spacer()
                Text(summary)
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                Button(action: refresh) {
                    ZStack {
                        if refreshing { ProgressView().controlSize(.small).accessibilityHidden(true) }
                        else { Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .semibold)) }
                    }.frame(width: 25, height: 22).contentShape(Rectangle())
                }.buttonStyle(.borderless).disabled(!connected || refreshing)
                    .accessibilityLabel("Refresh available disks").help("Refresh available disks")
            }.frame(height: 22)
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
                                let direct = canScan(disk)
                                Button(direct ? "Scan" : "Choose…") { scan(disk) }
                                    .disabled(busy || refreshing || failed).fixedSize()
                                    .accessibilityLabel((direct ? "Scan " : "Choose ") + disk.name)
                                    .help(direct ? "Scan this disk" : StoragePickerSource.disk(disk).explanation)
                            }
                        }
                    } else {
                        Text(!connected ? "Connect to read available disks." : failed ? "Available disks couldn’t be read." : "Reading available disks…")
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 140)
        }.frame(height: 218)
    }

    private var summary: String {
        guard loaded else { return "—" }
        if refreshing { return "Checking disks…" }
        if failed { return "Refresh needed" }
        return "\(disks.count) connected"
    }
}
