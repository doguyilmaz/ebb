import EbbCore
import SwiftUI

struct ExpandedExplorerChart: View {
    @ObservedObject var store: EbbStore
    @AppStorage("explore.mode") private var mode: ExplorerMode = .sunburst
    @AppStorage("explore.unique") private var unique = false
    @AppStorage("explore.age") private var age = false
    private var atRoot: Bool { store.path.isEmpty || store.path == store.status?.last?.root }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Button { Task { await store.openFolder(URL(fileURLWithPath: store.path).deletingLastPathComponent().path) } } label: { Label("Up", systemImage: "arrow.up") }
                    .disabled(atRoot).accessibilityLabel("Parent folder").help("Up one folder (⌘↑)")
                    .keyboardShortcut(.upArrow, modifiers: .command)
                FolderBreadcrumbs(path: store.path, root: store.status?.last?.root ?? store.path) { path in Task { await store.openFolder(path) } }
                ExplorerModePicker(selection: $mode, modes: [.sunburst, .treemap, .icicle]).fixedSize(horizontal: true, vertical: false)
                ExplorerDisplayMenu(unique: $unique, age: $age)
            }
            if let root = store.slice?.root {
                VStack(spacing: 14) {
                    ExplorerChartSurface(store: store, root: root, mode: mode, unique: unique, age: age, escape: { store.expandedChart = nil })
                    ExplorerChartFooter(root: root, path: store.path, mode: mode, unique: unique, age: age, now: DiskFormat.timestamp(store.status?.last?.time), canGoUp: !atRoot, hover: store.exploreState.mapHover)
                }.padding(18).modifier(StorageWorkspacePanel())
            } else { ProgressView("Reading the folder…").frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
    }
}
