import EbbCore
import SwiftUI

struct WorkspaceToolbar: ToolbarContent {
    @ObservedObject var store: EbbStore

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            HStack(spacing: 9) {
                Image(systemName: "internaldrive").font(.system(size: 19, weight: .regular)).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.status?.last.map { URL(fileURLWithPath: $0.root).lastPathComponent } ?? "ebb").font(.headline)
                    if let last = store.status?.last {
                        Text("Scanned \(DiskFormat.date(last.time))").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.help(store.status?.last?.root ?? "This Mac")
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
