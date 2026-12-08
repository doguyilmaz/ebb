import EbbCore
import SwiftUI

struct ExplorerChartSurface: View {
    @ObservedObject var store: EbbStore
    let root: DiskNode
    let base: String
    let mode: ExplorerMode
    let unique: Bool
    let age: Bool
    let revision: Int
    var expanded = false
    var escape: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var now: Double { DiskFormat.timestamp(store.status?.last?.time) }
    private var admitsInput: Bool { store.canUseBrowseChart(at: base, revision: revision) }
    private var mapFocusRequest: ExploreState.MapFocusRequest? {
        guard let request = store.exploreState.mapFocusRequest, request.expanded == expanded,
              FilePathKey.matches(request.path, base), request.revision == revision else { return nil }
        return request
    }
    private var cleanupSelection: Binding<FilePathSet> {
        Binding(get: { store.selectedPaths }, set: { paths in
            if admitsInput { store.selectedPaths = paths }
        })
    }

    var body: some View {
        Group {
            if (unique ? root.unique : root.alloc) == 0 {
                EmptyState(title: root.files == 0 ? "No file data to draw" : (unique ? "No unique space to draw" : "No allocated space to draw"), message: root.files == 0 ? "This folder and its subfolders have no file data in this scan." : "This folder contains \(root.files.formatted()) \(root.files == 1 ? "file" : "files") with no \(unique ? "unique" : "allocated") bytes in this view.", symbol: "folder") { EmptyView() }
                    .onAppear { if mapFocusRequest != nil { store.exploreState.mapFocusRequest = nil } }
            } else if mode != .list && mode != .files {
                NativeDiskMap(configuration: DiskMapConfiguration(root: root, base: base, mode: mode,
                    unique: unique, age: age, now: now, canGoUp: store.browseParentPath != nil, reduceMotion: reduceMotion,
                    interactionRevision: revision), open: open, cleanupSelection: cleanupSelection, inspect: inspect,
                    escape: escape, showContents: showContents, locateContents: locateContents, hoverLink: store.exploreState.mapHover,
                    allowsLiveFileActions: { store.canUseSavedLocation },
                    keyboardFocus: mapFocusRequest.map { request in { map in restoreFocus(request, on: map) } })
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).disabled(!admitsInput)
    }

    private func restoreFocus(_ request: ExploreState.MapFocusRequest, on map: DiskMapNSView) {
        guard store.exploreState.mapFocusRequest?.id == request.id, admitsInput,
              (store.expandedChart == .explorer) == request.expanded else { return }
        store.exploreState.mapFocusRequest = nil
        guard let window = map.window, window.makeFirstResponder(map), window.firstResponder === map else { return }
        if let item = request.highlight, let index = map.hoverIndices[item] {
            map.highlight(index, animated: false, controlsCursor: false)
        }
    }

    private func open(_ path: String) { Task { if admitsInput { await store.openFolder(path) } } }
    private func inspect(_ path: String) {
        guard admitsInput else { return }
        store.exploreState.detailTarget = PathDetailTarget(path: path, root: root, base: base)
    }
    private func showContents(_ path: String) { Task { if admitsInput { await store.showFolderContents(path) } } }
    private func locateContents(_ item: DiskMapHoverItem) {
        guard admitsInput, (store.expandedChart == .explorer) == expanded else { return }
        if expanded {
            store.expandedChart = nil
            store.exploreState.mapFocusRequest = nil
        }
        store.exploreState.contentsReveal = .init(path: base, revision: revision, item: item)
    }
}
