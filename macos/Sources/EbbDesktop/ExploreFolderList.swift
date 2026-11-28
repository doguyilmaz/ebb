import EbbCore
import SwiftUI

struct ExploreFolderList: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: ExploreState
    let root: DiskNode?
    var mode: ExplorerMode = .sunburst
    let unique: Bool
    let age: Bool
    let now: Double
    var allowsLiveFileActions = true
    let open: (String) -> Void
    var body: some View {
        let base = store.browsePath
        let revision = store.resultsRevision
        let filter = state.contentsFilter(at: base)
        let sort = ContentsSort(order: state.folderOrder, unique: unique)
        let rows = state.contentsRows(root: root, at: base, sort: sort, filter: filter)
        let hoverContext = root.flatMap { state.mapHover.contextID(root: $0, base: base) }
        let total = root.map { unique ? $0.unique : $0.alloc } ?? 0
        return VStack(spacing: 0) {
            contents(rows: rows.visible, total: total, base: base, revision: revision, hoverContext: hoverContext, filter: filter, sort: sort)
                .padding(.leading, 18).padding(.trailing, 18).padding(.top, 18)
            WorkspaceDivider()
            footer(count: rows.visible.count, total: rows.total, matching: filter, base: base, revision: revision)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func contents(rows: [ExploreFolderEntry], total: UInt64, base: String, revision: Int, hoverContext: UUID?, filter: String, sort: ContentsSort) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Contents").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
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
            EbbSearchField(prompt: "Filter map contents", text: Binding(
                get: { state.contentsFilter(at: base) },
                set: { value in
                    guard store.browsePath == base else { return }
                    state.setContentsFilter(value, at: base)
                }))
                // Retire the AppKit field editor when a new folder arrives.
                .id(base).disabled(root == nil)
            ExploreContentsScroll {
                LazyVStack(spacing: 4) {
                    ForEach(rows) { entry in
                        let node = entry.node, path = entry.path
                        let value = unique ? node.unique : node.alloc
                        let fraction = Double(value) / Double(max(1, total))
                        let color = age ? EbbTheme.ageColor(modified: node.modified, now: now) : Color(nsColor: EbbTheme.nativeMapBranchColor(entry.paletteIndex, mode: mode))
                        ExploreFolderListRow(node: node, path: path, value: value, fraction: fraction, color: node.isMapSummary || value == 0 ? EbbTheme.muted : color, hoverState: state.mapHover, hoverContext: hoverContext, selected: Binding(get: { store.selectedPaths.contains(path) }, set: { _ in
                            guard store.canUseBrowseChart(at: base, revision: revision) else { return }
                            store.togglePath(path, isProtected: node.cleanupProtection != nil)
                        }), allowsLiveFileActions: allowsLiveFileActions) {
                            guard store.canUseBrowseChart(at: base, revision: revision) else { return }
                            if node.isMapSummary {
                                Task { if store.canUseBrowseChart(at: base, revision: revision) { await store.showFolderContents(base) } }
                            }
                            else if node.kind == 0 { open(path) }
                            else { state.detailTarget = PathDetailTarget(path: path, layout: node.kind == 1 || node.kind == 2 ? .file : .standard) }
                        }
                    }
                    if rows.isEmpty, root != nil {
                        Text(filter.isEmpty ? "No entries on this map" : "No matches on this map")
                            .font(EbbTheme.body).foregroundStyle(EbbTheme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 20)
                    }
                }.padding(.trailing, 12).padding(.bottom, 24)
                    .background(ScrollBottomFadeAnchor(color: EbbTheme.nativePanel, bottomPadding: 24))
                    .background(ContentsScrollAnchor(store: store, path: base, filter: filter, sort: sort).frame(width: 0, height: 0))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func footer(count: Int, total: Int, matching filter: String, base: String, revision: Int) -> some View {
        let entryCount = filter.isEmpty ? "\(count.formatted())" : "\(count.formatted()) of \(total.formatted())"
        let unit = total == 1 ? "map entry" : "map entries"
        return HStack(spacing: 12) {
            Text("\(entryCount) \(unit)")
                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).monospacedDigit()
                .lineLimit(1).opacity(root == nil ? 0 : 1).accessibilityHidden(root == nil)
            Spacer(minLength: 0)
            Button {
                Task {
                    guard store.canUseBrowseChart(at: base, revision: revision), state.contentsFilter(at: base) == filter else { return }
                    await store.showFolderContents(base, matching: filter)
                }
            } label: {
                Label(filter.isEmpty ? "Open file list" : "Search file list", systemImage: "arrow.right")
                    .font(EbbTheme.caption.weight(.medium)).fixedSize()
            }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).disabled(root == nil)
                .help(filter.isEmpty ? "Open the list of files and folders here." : "Use the same search in this folder’s file list.")
        }.padding(.horizontal, 18).frame(height: 42)
    }
}
