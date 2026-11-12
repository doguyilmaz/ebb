import EbbCore
import SwiftUI

struct WorkspaceToolbar: ToolbarContent {
    @ObservedObject var store: EbbStore

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            HStack(spacing: 7) {
                Image(systemName: "internaldrive").font(.system(size: 14)).foregroundStyle(.secondary)
                Text(store.status?.last.map { $0.root == "/" ? "This Mac" : URL(fileURLWithPath: $0.root).lastPathComponent } ?? "ebb")
                    .font(.system(size: 12, weight: .semibold)).lineLimit(1).truncationMode(.middle)
            }.frame(maxWidth: 260).frame(height: 22)
                .help(store.status?.last.map { "\($0.root)\nScanned \(DiskFormat.date($0.time))" } ?? "This Mac")
        }
        ToolbarItem(placement: .principal) { Spacer() }
        ToolbarItem(placement: .status) {
            if store.scanRunning { ScanIndicator(state: store.liveScan) }
            else if let action = store.busyAction {
                HStack { ProgressView().controlSize(.small); Text(action).font(.callout) }
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { store.showCommands.toggle() } label: { Label("Search", systemImage: "magnifyingglass") }
                .help("Find files, folders and commands · ⌘K")
                .popover(isPresented: $store.showCommands) { EbbCommandPalette(store: store) }
            Button { Task { await store.refresh() } } label: { Label("Refresh", systemImage: "arrow.clockwise") }.help("Refresh · ⌘R")
            if store.scanRunning {
                Button("Stop scan", systemImage: "stop.circle") { Task { await store.stopScan() } }
            } else {
                Menu {
                    Button("Scan again") { Task { await store.scan(root: store.status?.last?.root) } }
                    Button("Scan everything again") { Task { await store.scan(root: store.status?.last?.root, full: true) } }
                    Button("Choose a folder…") { Task { await store.browseForScan() } }
                } label: { Label("Scan", systemImage: "viewfinder") }.disabled(store.working)
            }
            Button { store.showHelp = true } label: { Label("Help", systemImage: "questionmark.circle") }
        }
    }
}
