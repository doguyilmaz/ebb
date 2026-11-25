import EbbCore
import SwiftUI

struct DashboardMapView: View {
    @ObservedObject var store: EbbStore
    let snapshot: Meta
    var expanded = false
    var overviewHeight: CGFloat = 368
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if expanded { EbbCard { content } }
            else { content.padding(24).frame(height: overviewHeight) }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("What is taking up space").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                    if !expanded {
                        Text("\(snapshot.files.formatted()) \(snapshot.files == 1 ? "file" : "files") in this scan")
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    }
                }
                Spacer()
                if expanded { Text(DiskFormat.bytes(snapshot.scanned)).font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(EbbTheme.muted) }
                if !expanded { ChartExpandButton(chart: .overviewMap) { store.expandedChart = .overviewMap } }
                Button { Task { await store.openFolder(snapshot.root) } } label: { Label("Browse", systemImage: "arrow.right").font(.system(size: 13, weight: .medium)) }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).accessibilityLabel("Open full folder map")
            }
            if store.overviewPhase(.map) == .ready, let slice = store.overviewSlice, slice.path == snapshot.root, let root = slice.root {
                Group {
                    if expanded {
                        SunburstChart(root: root, base: snapshot.root, unique: false, age: false, now: DiskFormat.timestamp(snapshot.time), canGoUp: false, open: open, cleanupSelection: $store.selectedPaths, inspect: inspect, escape: { store.expandedChart = nil }, showContents: showContents, allowsLiveFileActions: { store.currentSavedLocationIssue == nil })
                    } else {
                        OverviewMapSurface(configuration: DiskMapConfiguration(root: root, base: snapshot.root, mode: .sunburst, unique: false, age: false, now: DiskFormat.timestamp(snapshot.time), canGoUp: false, reduceMotion: reduceMotion), open: open, cleanupSelection: $store.selectedPaths, inspect: inspect, showContents: showContents, allowsLiveFileActions: { store.currentSavedLocationIssue == nil })
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.overviewPhase(.map) == .pending {
                ProgressView("Reading folder map…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            else {
                VStack(spacing: 10) {
                    Image(systemName: "folder.badge.questionmark").font(.system(size: 30)).foregroundStyle(EbbTheme.muted)
                    Text("Folder map unavailable").font(EbbTheme.heading.weight(.medium))
                    Text("Open Browse to read this location again.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if !expanded {
                HStack(spacing: 7) {
                    Image(systemName: "cursorarrow.rays")
                    Text("Choose an item to explore")
                    Spacer()
                    Text("On-disk size")
                        .help("Space occupied on disk, including filesystem blocks and sparse allocation.")
                }.font(.system(size: 13)).foregroundStyle(EbbTheme.muted).frame(height: 20)
            }
        }
    }

    private func open(_ path: String) { Task { await store.openFolder(path) } }
    private func showContents(_ path: String) { Task { await store.showFolderContents(path) } }
    private func inspect(_ path: String) {
        let target = store.overviewSlice?.root.map { PathDetailTarget(path: path, root: $0, base: snapshot.root) } ?? PathDetailTarget(path: path)
        let folder = FolderBreadcrumb.parent(path: path, root: snapshot.root) ?? snapshot.root
        let source = SavedScanSource(client: store.client, scan: snapshot)
        Task {
            guard source.owns(store), !Task.isCancelled else { return }
            await store.openFolder(folder)
            guard source.owns(store), !Task.isCancelled, store.section == .explore,
                  store.pendingFolderPath == folder || store.path == folder else { return }
            store.exploreState.detailTarget = target
        }
    }
}
