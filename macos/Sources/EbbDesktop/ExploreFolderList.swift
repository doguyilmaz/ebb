import EbbCore
import SwiftUI

struct ExploreFolderList: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: ExploreState
    let root: DiskNode
    let unique: Bool
    let age: Bool
    let now: Double
    let open: (String) -> Void
    var body: some View {
        let rows = ExploreFolderEntry.listing(root: root, base: store.path, query: state.filter, unique: unique, order: state.folderOrder)
        let hoverContext = state.mapHover.contextID(root: root, base: store.path)
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text("Contents").font(.system(size: 17, weight: .semibold))
                Text("\(rows.count)").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                Spacer()
                Menu {
                    Picker("Sort contents", selection: $state.folderOrder) {
                        ForEach(ExploreFolderOrder.allCases) { Text($0.title).tag($0) }
                    }
                } label: { Text(state.folderOrder.title).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary) }
                    .menuStyle(.borderlessButton).fixedSize()
                    .accessibilityLabel("Sort contents · " + state.folderOrder.title)
                    .help(state.folderOrder.title)
            }
            EbbSearchField(prompt: "Find a folder or file", text: $state.filter)
            WorkspaceScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(rows) { entry in
                        let node = entry.node, path = entry.path
                        let value = unique ? node.unique : node.alloc
                        let fraction = Double(value) / Double(max(1, unique ? root.unique : root.alloc))
                        let color = age ? EbbTheme.ageColor(modified: node.modified, now: now) : EbbTheme.palette[entry.paletteIndex % EbbTheme.palette.count]
                        ExploreFolderListRow(node: node, path: path, value: value, fraction: fraction, color: node.isMapSummary ? EbbTheme.muted : color, hoverState: state.mapHover, hoverContext: hoverContext, selected: Binding(get: { store.selectedPaths.contains(path) }, set: { _ in store.togglePath(path) })) {
                            if node.isMapSummary { let folder = store.path; Task { await store.showFolderContents(folder) } }
                            else if node.kind == 0 { open(path) }
                            else { state.detailTarget = PathDetailTarget(path: path, layout: node.kind == 1 || node.kind == 2 ? .file : .standard) }
                        }
                    }
                    if rows.isEmpty { Text("No matching items.").font(.callout).foregroundStyle(EbbTheme.muted).padding(.vertical, 20) }
                }.padding(.trailing, 12)
            }
            Button { state.detailTarget = PathDetailTarget(path: store.path) } label: {
                HStack { Label("Folder details", systemImage: "info.circle"); Spacer(); Image(systemName: "arrow.up.right") }.font(.system(size: 13))
            }.buttonStyle(.borderless).foregroundStyle(EbbTheme.blue)
        }.padding(18).frame(width: 370, alignment: .topLeading).frame(maxHeight: .infinity)
            .background(EbbTheme.paper.opacity(0.5))
            .overlay(alignment: .leading) { Rectangle().fill(EbbTheme.line.opacity(0.6)).frame(width: 0.5) }
    }
}
