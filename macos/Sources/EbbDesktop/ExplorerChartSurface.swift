import EbbCore
import SwiftUI

struct ExplorerChartSurface: View {
    @ObservedObject var store: EbbStore
    let root: DiskNode
    let mode: ExplorerMode
    let unique: Bool
    let age: Bool
    var escape: (() -> Void)? = nil
    private var now: Double { DiskFormat.timestamp(store.status?.last?.time) }
    private var atRoot: Bool { store.path == store.status?.last?.root }

    var body: some View {
        VStack(spacing: 14) {
            Group {
                if (unique ? root.unique : root.alloc) == 0 {
                    EmptyState(title: root.files == 0 ? "No file data to draw" : (unique ? "No unique space to draw" : "No allocated space to draw"), message: root.files == 0 ? "This folder and its subfolders have no file data in this scan." : "This folder contains \(root.files.formatted()) \(root.files == 1 ? "file" : "files") with no \(unique ? "unique" : "allocated") bytes in this view.", symbol: "folder") { EmptyView() }
                } else {
                switch mode {
                case .sunburst:
                    SunburstChart(root: root, base: store.path, unique: unique, age: age, now: now, canGoUp: !atRoot, open: open, select: store.togglePath, inspect: inspect, escape: escape, showContents: showContents, hoverLink: store.exploreState.mapHover)
                case .treemap:
                    DiskTreemapView(root: root, base: store.path, unique: unique, age: age, now: now, open: open, select: store.togglePath, inspect: inspect, escape: escape, showContents: showContents, canGoUp: !atRoot, hoverLink: store.exploreState.mapHover)
                case .icicle:
                    IcicleChart(root: root, base: store.path, unique: unique, age: age, now: now, open: open, select: store.togglePath, inspect: inspect, escape: escape, showContents: showContents, canGoUp: !atRoot, hoverLink: store.exploreState.mapHover)
                default: EmptyView()
                }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 14) {
                DiskMapCaption(configuration: DiskMapConfiguration(root: root, base: store.path, mode: mode, unique: unique, age: age, now: now, canGoUp: !atRoot, reduceMotion: true), state: store.exploreState.mapHover)
                    .frame(maxWidth: .infinity).frame(height: 36)
                VStack(alignment: .trailing, spacing: 5) {
                    Text(unique ? "Unique data" : "On-disk size")
                if age {
                    HStack(spacing: 6) {
                    Circle().fill(EbbTheme.ageColor(modified: Int64(now), now: now)).frame(width: 6, height: 6)
                    Text("Recent")
                    LinearGradient(colors: [EbbTheme.ageColor(modified: Int64(now), now: now), EbbTheme.ageColor(modified: Int64(now - 731 * 86_400), now: now)], startPoint: .leading, endPoint: .trailing).frame(width: 65, height: 4).clipShape(Capsule())
                    Text("2+ years")
                    }
                } else if mode == .sunburst && !atRoot {
                    Text("Center goes back")
                }
                }.fixedSize()
            }.frame(height: 36).font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
        }
    }

    private func open(_ path: String) { Task { await store.openFolder(path) } }
    private func inspect(_ path: String) { store.exploreState.detailTarget = PathDetailTarget(path: path, root: root, base: store.path) }
    private func showContents(_ path: String) { Task { await store.showFolderContents(path) } }
}
