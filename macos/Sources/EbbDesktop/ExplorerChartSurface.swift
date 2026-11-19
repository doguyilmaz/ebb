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
    var escape: (() -> Void)? = nil
    private var now: Double { DiskFormat.timestamp(store.status?.last?.time) }
    private var atRoot: Bool { base == store.status?.last?.root }
    private var admitsInput: Bool { revision == store.resultsRevision && !store.browseChartIsStale }
    private var cleanupSelection: Binding<Set<String>> {
        Binding(get: { store.selectedPaths }, set: { paths in
            if admitsInput { store.selectedPaths = paths }
        })
    }

    var body: some View {
        Group {
            if (unique ? root.unique : root.alloc) == 0 {
                EmptyState(title: root.files == 0 ? "No file data to draw" : (unique ? "No unique space to draw" : "No allocated space to draw"), message: root.files == 0 ? "This folder and its subfolders have no file data in this scan." : "This folder contains \(root.files.formatted()) \(root.files == 1 ? "file" : "files") with no \(unique ? "unique" : "allocated") bytes in this view.", symbol: "folder") { EmptyView() }
            } else {
                switch mode {
                case .sunburst:
                    SunburstChart(root: root, base: base, unique: unique, age: age, now: now, canGoUp: !atRoot, open: open, cleanupSelection: cleanupSelection, inspect: inspect, escape: escape, showContents: showContents, hoverLink: store.exploreState.mapHover, interactionRevision: revision)
                case .treemap:
                    DiskTreemapView(root: root, base: base, unique: unique, age: age, now: now, open: open, cleanupSelection: cleanupSelection, inspect: inspect, escape: escape, showContents: showContents, canGoUp: !atRoot, hoverLink: store.exploreState.mapHover, interactionRevision: revision)
                case .icicle:
                    IcicleChart(root: root, base: base, unique: unique, age: age, now: now, open: open, cleanupSelection: cleanupSelection, inspect: inspect, escape: escape, showContents: showContents, canGoUp: !atRoot, hoverLink: store.exploreState.mapHover, interactionRevision: revision)
                default: EmptyView()
                }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).disabled(!admitsInput)
    }

    private func open(_ path: String) { Task { if admitsInput { await store.openFolder(path) } } }
    private func inspect(_ path: String) {
        guard admitsInput else { return }
        store.exploreState.detailTarget = PathDetailTarget(path: path, root: root, base: base)
    }
    private func showContents(_ path: String) { Task { if admitsInput { await store.showFolderContents(path) } } }
}
