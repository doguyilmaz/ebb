import EbbCore
import SwiftUI

struct ExploreFolderList: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: ExploreState
    let root: DiskNode?
    let unique: Bool
    let age: Bool
    let now: Double
    let open: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let base = store.browsePath
        let revision = store.resultsRevision
        let rows = root.map { ExploreFolderEntry.listing(root: $0, base: base, query: state.filter, unique: unique, order: state.folderOrder) } ?? []
        let hoverContext = root.flatMap { state.mapHover.contextID(root: $0, base: base) }
        let total = root.map { unique ? $0.unique : $0.alloc } ?? 0
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Contents").font(.system(size: 17, weight: .semibold))
                if root != nil { Text("\(rows.count)").font(.system(size: 13)).foregroundStyle(EbbTheme.muted) }
                Spacer()
                Menu {
                    Picker("Sort contents", selection: $state.folderOrder) {
                        ForEach(ExploreFolderOrder.allCases) { Text($0.title).tag($0) }
                    }
                } label: { Text(state.folderOrder.title).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary) }
                    .menuStyle(.borderlessButton).fixedSize()
                    .accessibilityLabel("Sort contents · " + state.folderOrder.title)
                    .help(state.folderOrder.title).disabled(root == nil)
            }.frame(height: 24)
            EbbSearchField(prompt: "Find a folder or file", text: $state.filter).disabled(root == nil)
            WorkspaceScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(rows) { entry in
                        let node = entry.node, path = entry.path
                        let value = unique ? node.unique : node.alloc
                        let fraction = Double(value) / Double(max(1, total))
                        let color = age ? EbbTheme.ageColor(modified: node.modified, now: now) : EbbTheme.palette[entry.paletteIndex % EbbTheme.palette.count]
                        ExploreFolderListRow(node: node, path: path, value: value, fraction: fraction, color: node.isMapSummary ? EbbTheme.muted : color, hoverState: state.mapHover, hoverContext: hoverContext, selected: Binding(get: { store.selectedPaths.contains(path) }, set: { _ in
                            guard revision == store.resultsRevision, !store.browseChartIsStale else { return }
                            store.togglePath(path)
                        })) {
                            guard revision == store.resultsRevision, !store.browseChartIsStale else { return }
                            if node.isMapSummary { Task { await store.showFolderContents(base) } }
                            else if node.kind == 0 { open(path) }
                            else { state.detailTarget = PathDetailTarget(path: path, layout: node.kind == 1 || node.kind == 2 ? .file : .standard) }
                        }
                    }
                    if rows.isEmpty, root != nil { Text(state.filter.isEmpty ? "No items to show." : "No matching items.").font(.callout).foregroundStyle(EbbTheme.muted).padding(.vertical, 20) }
                }.padding(.trailing, 12).padding(.bottom, 16)
                    .id(base)
                    .transition(.opacity)
            }.overlay(alignment: .bottom) {
                LinearGradient(colors: [EbbTheme.panel.opacity(0), EbbTheme.panel], startPoint: .top, endPoint: .bottom)
                    .frame(height: 18).allowsHitTesting(false)
            }.animation(EbbMotion.morph(reduceMotion: reduceMotion), value: base)
        }.padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
