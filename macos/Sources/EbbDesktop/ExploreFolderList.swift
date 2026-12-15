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
        let revision = store.browseChartRevision
        let filter = state.contentsFilter(at: base)
        let sort = ContentsSort(order: state.folderOrder, unique: unique)
        let rows = state.contentsRows(root: root, at: base, sort: sort, filter: filter)
        let reveal = state.contentsReveal.flatMap { FilePathKey.matches($0.path, base) && $0.revision == revision ? $0 : nil }
        let outsideFilter: ExploreFolderEntry? = reveal.flatMap { request in
            guard root != nil, !filter.isEmpty, !rows.visible.contains(where: { $0.id == request.item }) else { return nil }
            return state.contentsEntry(for: request.item)
        }
        let visible = outsideFilter.map { [$0] + rows.visible } ?? rows.visible
        let hoverContext = root.flatMap { state.mapHover.contextID(root: $0, base: base) }
        let total = root.map { unique ? $0.unique : $0.alloc } ?? 0
        return VStack(spacing: 0) {
            contents(rows: visible, total: total, matched: unique ? rows.matchedUnique : rows.matchedAllocation, base: base, revision: revision, hoverContext: hoverContext, filter: filter, sort: sort,
                     reveal: reveal, outsideFilter: outsideFilter?.id)
                .padding(.leading, 18).padding(.trailing, 18).padding(.top, 18)
            WorkspaceDivider()
            footer(count: rows.visible.count, total: rows.total, matching: filter, base: base, revision: revision)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func contents(rows: [ExploreFolderEntry], total: UInt64, matched: UInt64, base: String, revision: Int, hoverContext: UUID?, filter: String,
                          sort: ContentsSort, reveal: ExploreState.ContentsReveal?, outsideFilter: DiskMapHoverItem?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(filter.isEmpty ? "Contents" : "Matches").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                if !filter.isEmpty, root != nil {
                    Text(DiskFormat.bytes(matched)).font(EbbTheme.body.weight(.medium)).monospacedDigit()
                        .lineLimit(1).foregroundStyle(EbbTheme.tide)
                        .help(unique ? "Unique size of matching map entries" : "Disk size of matching map entries")
                }
                Spacer()
                Menu {
                    Picker("Sort contents", selection: $state.folderOrder) {
                        ForEach(ExploreFolderOrder.allCases) { Text($0.title).tag($0) }
                    }
                } label: { Text(state.folderOrder.title).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary) }
                    .menuStyle(.borderlessButton).fixedSize()
                    .accessibilityLabel("Sort contents · " + state.folderOrder.title)
                    .help(state.folderOrder.title).disabled(root == nil)
            }.frame(maxWidth: .infinity, minHeight: 24, maxHeight: 24, alignment: .leading)
            EbbSearchField(prompt: "Filter map contents", text: Binding(
                get: { state.contentsFilter(at: base) },
                set: { value in
                    guard FilePathKey.matches(store.browsePath, base) else { return }
                    state.setContentsFilter(value, at: base)
                }))
                // Retire the AppKit field editor when a new folder arrives.
                .id(FilePathKey(path: base)).disabled(root == nil)
            ExploreContentsScroll(store: store, rows: rows,
                reading: .init(path: base, filter: filter, sort: sort, revision: revision,
                    emptyMessage: root == nil ? nil : filter.isEmpty ? "No entries on this map" : "No matches on this map"),
                appearance: .init(mode: mode, unique: unique, age: age, now: now, total: total,
                    hoverContext: hoverContext, selectedPaths: store.selectedPaths,
                    allowsLiveFileActions: allowsLiveFileActions), reveal: reveal, outsideFilter: outsideFilter, openFolder: open)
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
