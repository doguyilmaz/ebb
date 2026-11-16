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
    private var children: [(offset: Int, element: DiskNode)] {
        Array((root.children ?? []).enumerated()).filter { ($0.element.kind < 3 || $0.element.isMapSummary) && (state.filter.isEmpty || $0.element.mapTitle.localizedCaseInsensitiveContains(state.filter)) }
    }

    var body: some View {
        let rows = children
        let hoverContext = state.mapHover.contextID(root: root, base: store.path)
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Contents").font(.system(size: 17, weight: .semibold))
                Spacer()
                Text("\(rows.count)").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
            }
            EbbSearchField(prompt: "Find a folder or file", text: $state.filter)
            WorkspaceScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(rows, id: \.element.id) { index, node in
                        let path = URL(fileURLWithPath: store.path).appendingPathComponent(node.name).path
                        let value = unique ? node.unique : node.alloc
                        let fraction = Double(value) / Double(max(1, unique ? root.unique : root.alloc))
                        let color = age ? EbbTheme.ageColor(modified: node.modified, now: now) : EbbTheme.palette[index % EbbTheme.palette.count]
                        ExploreFolderListRow(node: node, path: path, value: value, fraction: fraction, color: node.isMapSummary ? EbbTheme.muted : color, hoverState: state.mapHover, hoverContext: hoverContext, selected: Binding(get: { store.selectedPaths.contains(path) }, set: { _ in store.togglePath(path) })) {
                            if node.isMapSummary { let folder = store.path; Task { await store.showFolderContents(folder) } }
                            else if node.kind == 0 { open(path) }
                            else { state.inspectedPath = path }
                        }
                    }
                    if rows.isEmpty { Text("No matching items.").font(.callout).foregroundStyle(EbbTheme.muted).padding(.vertical, 20) }
                }.padding(.trailing, 12)
            }
            Button { state.inspectedPath = store.path } label: {
                HStack { Label("Folder details", systemImage: "info.circle"); Spacer(); Image(systemName: "arrow.up.right") }.font(.system(size: 13))
            }.buttonStyle(.borderless).foregroundStyle(EbbTheme.blue)
        }.padding(18).frame(width: 350, alignment: .topLeading).frame(maxHeight: .infinity)
            .background(EbbTheme.paper.opacity(0.5))
            .overlay(alignment: .leading) { Rectangle().fill(EbbTheme.line.opacity(0.6)).frame(width: 0.5) }
    }
}
