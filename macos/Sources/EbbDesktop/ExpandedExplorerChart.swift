import EbbCore
import SwiftUI

struct ExpandedExplorerChart: View {
    @ObservedObject var store: EbbStore
    @AppStorage("explore.mode") private var mode: ExplorerMode = .sunburst
    @AppStorage("explore.unique") private var unique = false
    @AppStorage("explore.age") private var age = false
    private var path: String { store.browsePath }
    private var atRoot: Bool { path.isEmpty || path == store.status?.last?.root }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Button { Task { await store.openFolder(URL(fileURLWithPath: path).deletingLastPathComponent().path) } } label: { Label("Up", systemImage: "arrow.up") }
                    .disabled(atRoot).accessibilityLabel("Parent folder").help("Up one folder (⌘↑)")
                    .keyboardShortcut(.upArrow, modifiers: .command)
                FolderBreadcrumbs(path: path, root: store.status?.last?.root ?? path) { path in Task { await store.openFolder(path) } }
                ExplorerModePicker(selection: $mode, modes: [.sunburst, .treemap, .icicle]).fixedSize(horizontal: true, vertical: false)
                ExplorerDisplayMenu(unique: $unique, age: $age)
            }
            if let root = store.browseChartSlice?.root {
                VStack(spacing: 14) {
                    ExplorerChartSurface(store: store, root: root, base: path, mode: mode, unique: unique, age: age,
                        revision: store.resultsRevision, escape: { store.expandedChart = nil })
                    ExplorerChartFooter(root: root, path: path, mode: mode, unique: unique, age: age, now: DiskFormat.timestamp(store.status?.last?.time), canGoUp: !atRoot, hover: store.exploreState.mapHover)
                        .disabled(store.browseChartIsStale)
                }.padding(18).modifier(StorageWorkspacePanel())
            } else { ProgressView("Reading the folder…").frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
    }
}
