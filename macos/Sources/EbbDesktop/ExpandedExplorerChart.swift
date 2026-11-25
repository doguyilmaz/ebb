import EbbCore
import SwiftUI

struct ExpandedExplorerChart: View {
    @ObservedObject var store: EbbStore
    @AppStorage("explore.mode") private var mode: ExplorerMode = .sunburst
    @AppStorage("explore.unique") private var unique = false
    @AppStorage("explore.age") private var age = false
    private var path: String { store.browsePath }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Button { if let parent = store.browseParentPath { open(parent) } } label: { Label("Up", systemImage: "arrow.up") }
                    .disabled(store.browseParentPath == nil).accessibilityLabel("Parent folder").help("Up one folder (⌘↑)")
                    .keyboardShortcut(.upArrow, modifiers: .command)
                FolderBreadcrumbs(path: path, root: store.status?.last?.root ?? path, open: open)
                ExplorerModePicker(selection: $mode, modes: [.sunburst, .treemap, .icicle]).fixedSize(horizontal: true, vertical: false)
                ExplorerDisplayMenu(unique: $unique, age: $age)
            }
            if let root = store.browseChartSlice?.root {
                VStack(spacing: 14) {
                    ExplorerChartSurface(store: store, root: root, base: path, mode: mode, unique: unique, age: age,
                        revision: store.resultsRevision, escape: { store.expandedChart = nil })
                    ExplorerChartFooter(root: root, path: path, mode: mode, unique: unique, age: age,
                        now: DiskFormat.timestamp(store.status?.last?.time), parent: store.browseParentPath,
                        hover: store.exploreState.mapHover, open: open)
                }.padding(18).modifier(StorageWorkspacePanel())
            } else { ProgressView("Reading the folder…").frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
    }

    private func open(_ path: String) { Task { await store.openFolder(path) } }
}
