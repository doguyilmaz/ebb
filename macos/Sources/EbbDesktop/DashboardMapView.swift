import EbbCore
import SwiftUI

struct DashboardMapView: View {
    @ObservedObject var store: EbbStore
    let snapshot: Meta
    let revision: Int
    let slice: DiskSlice?
    let phase: OverviewReadPhase
    @AppStorage("storage.mapStyle") private var savedStyle: OverviewStyle?
    @AppStorage("storage.flow") private var legacyFlow = true
    private var style: OverviewStyle { savedStyle ?? (legacyFlow ? .orbit : .rings) }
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
        let source = SavedScanSource(client: store.client, scan: snapshot)
        let current = canNavigate(source)
        let root = phase == .ready && slice?.path == snapshot.root ? slice?.root : nil
        return VStack(alignment: .leading, spacing: 16) {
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
                Picker("Storage view", selection: Binding(get: { style }, set: { savedStyle = $0 })) {
                    ForEach(OverviewStyle.allCases, id: \.self) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                .labelsHidden().pickerStyle(.segmented).fixedSize()
                .help(style.help).disabled(root == nil)
                if !expanded {
                    ChartExpandButton(chart: .overviewMap) {
                        if canNavigate(source) { store.expandedChart = .overviewMap }
                    }.disabled(!current)
                }
                Button { open(snapshot.root, source: source) } label: { Label("Browse", systemImage: "arrow.right").font(.system(size: 13, weight: .medium)) }
                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).accessibilityLabel("Open full folder map").disabled(!current)
            }
            if let root {
                let enter: (String) -> Void = { open($0, source: source) }
                let contents: (String) -> Void = { showContents($0, source: source) }
                let details: (String) -> Void = { inspect($0, root: root, source: source) }
                let allowsFiles = { canNavigate(source) && store.canUseSavedLocation }
                Group {
                    if expanded && style == .rings {
                        SunburstChart(root: root, base: snapshot.root, unique: false, age: false, now: DiskFormat.timestamp(snapshot.time), canGoUp: false, open: enter, cleanupSelection: $store.selectedPaths, inspect: details, escape: { store.expandedChart = nil }, showContents: contents, allowsLiveFileActions: allowsFiles)
                    } else {
                        OverviewMapSurface(configuration: DiskMapConfiguration(root: root, base: snapshot.root, mode: .sunburst, unique: false, age: false, now: DiskFormat.timestamp(snapshot.time), canGoUp: false, reduceMotion: reduceMotion, overviewStyle: style).overview(expanded: expanded), open: enter, cleanupSelection: $store.selectedPaths, inspect: details, showContents: contents, allowsLiveFileActions: allowsFiles)
                            .onAppear { StartupTiming.mark(.folderMapAppeared) }
                    }
                }.disabled(!current).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if phase == .pending {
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
                    if !source.owns(store) || revision != store.resultsRevision {
                        Image(systemName: "clock").accessibilityHidden(true)
                        Text(store.status?.last == snapshot ? "Updating scan details…" : "Opening the new scan…")
                    } else if root?.children?.isEmpty == false {
                        Image(systemName: "cursorarrow.rays").accessibilityHidden(true)
                        Text("Choose an item to explore")
                    }
                    Spacer()
                    if root != nil {
                        Text("On-disk size")
                            .help("Space occupied on disk, including filesystem blocks and sparse allocation.")
                    }
                }.font(.system(size: 13)).foregroundStyle(EbbTheme.muted).frame(height: 20)
            }
        }
    }

    private func canNavigate(_ source: SavedScanSource) -> Bool {
        !Task.isCancelled && store.section == .overview && source.owns(store) && revision == store.resultsRevision
    }

    private func open(_ path: String, source: SavedScanSource) {
        Task {
            guard canNavigate(source) else { return }
            await store.openFolder(path)
        }
    }

    private func showContents(_ path: String, source: SavedScanSource) {
        Task {
            guard canNavigate(source) else { return }
            await store.showFolderContents(path)
        }
    }

    private func inspect(_ path: String, root: DiskNode, source: SavedScanSource) {
        guard canNavigate(source) else { return }
        store.exploreState.detailTarget = PathDetailTarget(path: path, root: root, base: snapshot.root)
    }
}
