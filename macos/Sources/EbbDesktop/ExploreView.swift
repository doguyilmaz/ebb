import EbbCore
import Foundation
import SwiftUI

struct ExploreView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: ExploreState
    @AppStorage("explore.mode") private var mode: ExplorerMode = .sunburst
    @AppStorage("explore.unique") private var unique = false
    @AppStorage("explore.age") private var age = false
    @AppStorage("explore.fileMinimum") private var fileMinimum = 100
    @AppStorage("explore.fileAge") private var fileAge = 0

    init(store: EbbStore) {
        self.store = store
        state = store.exploreState
    }

    private var graphMode: Bool { mode != .list && mode != .files }
    private var supportsDirectory: Bool { store.engineCapabilities.contains("directory-list-v1") }
    private var directoryResponse: DirectoryResponse? { state.directory.response.flatMap { $0.path == store.path ? $0 : nil } }
    private var directoryKey: String { "\(store.resultsRevision)|\(store.status?.last?.id ?? "")|\(store.path)|\(state.filter)|\(state.directoryLimit)" }
    private var directoryReady: Bool {
        if case .loaded(let key, _) = state.directory { return key == directoryKey && directoryResponse != nil }
        return false
    }
    private var visible: [FileItem] {
        if mode == .list && supportsDirectory { return directoryResponse?.items ?? [] }
        return (mode == .files ? state.files : store.children).filter { state.filter.isEmpty || $0.name.localizedCaseInsensitiveContains(state.filter) }
    }
    private var atRoot: Bool { store.path.isEmpty || store.path == store.status?.last?.root }
    private var scanTime: Double { DiskFormat.timestamp(store.status?.last?.time) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 14) {
                    Button { open(URL(fileURLWithPath: store.path).deletingLastPathComponent().path) } label: { Label("Up", systemImage: "arrow.up") }
                        .disabled(atRoot).accessibilityLabel("Parent folder").help("Up one folder (⌘↑)")
                        .keyboardShortcut(.upArrow, modifiers: .command)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(store.path.isEmpty ? "Browse" : DiskFormat.locationName(store.path))
                            .font(.system(size: 23, weight: .semibold)).lineLimit(1).truncationMode(.middle).help(store.path)
                        FolderBreadcrumbs(path: store.path, root: store.status?.last?.root ?? store.path, open: open)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Spacer(minLength: 15)
                    if let root = store.slice?.root {
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(DiskFormat.bytes(unique && graphMode ? root.unique : root.alloc)).font(EbbTheme.number(22)).monospacedDigit()
                            Text("\(root.files.formatted()) \(root.files == 1 ? "file" : "files")").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                        }
                    }
                }
                HStack(spacing: 10) {
                    ExplorerModePicker(selection: $mode).fixedSize(horizontal: true, vertical: false)
                    ExplorerNavigationFeedback(path: store.pendingFolderPath)
                    if graphMode {
                        ExplorerDisplayMenu(unique: $unique, age: $age)
                        ChartExpandButton(chart: .explorer) { store.expandedChart = .explorer }.disabled(store.slice == nil)
                    } else {
                        EbbSearchField(prompt: "Filter this folder", text: $state.filter).frame(width: 200)
                    }
                }
            }.padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 16)
            if graphMode, let root = store.slice?.root {
                HStack(alignment: .top, spacing: 0) {
                    ExplorerChartSurface(store: store, root: root, mode: mode, unique: unique, age: age)
                        .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
                    ExploreFolderList(store: store, state: state, root: root, unique: unique, age: age, now: scanTime, open: open)
                }.background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 18))
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(EbbTheme.line.opacity(0.7), lineWidth: 0.5))
                    .padding(.horizontal, 24).padding(.bottom, 22)
            } else if !graphMode {
                if mode == .files {
                    HStack {
                        Picker("Minimum size", selection: $fileMinimum) {
                            Text("1 MB+").tag(1)
                            Text("100 MB+").tag(100)
                            Text("1 GB+").tag(1000)
                        }.pickerStyle(.segmented).labelsHidden().frame(width: 230)
                        Picker("Age", selection: $fileAge) {
                            Text("Any age").tag(0)
                            Text("6 months+").tag(182)
                            Text("1 year+").tag(365)
                            Text("2 years+").tag(730)
                        }.pickerStyle(.segmented).labelsHidden().frame(width: 330)
                        Spacer()
                        Text(state.filesLoading ? "Updating…" : "\(state.files.count) \(state.files.count == 1 ? "file" : "files")").font(EbbTheme.body(13)).foregroundStyle(EbbTheme.muted)
                    }.padding(.horizontal, 22).padding(.bottom, 12)
                        .task(id: "\(store.resultsRevision)|\(store.status?.last?.id ?? "")|\(store.path)|\(fileMinimum)|\(fileAge)") { await loadFiles() }
                }
                fileList.padding(.top, 5).background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 13)).padding(.horizontal, 22).padding(.bottom, 16)
            } else if store.loading {
                ProgressView("Reading the scan…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                EmptyState(title: "No scan yet", message: "Scan this Mac or choose a folder to explore its space.", symbol: "internaldrive") { EmptyView() }
            }
        }
        .sheet(item: $state.detailTarget) { target in
            PathDetailView(store: store, target: target).id(target.id)
        }
    }

    private var fileList: some View {
        VStack(spacing: 0) {
            NativeFileTable(items: visible, state: state, contextKey: store.path + "|" + mode.rawValue, basePath: store.path, showsFileCount: mode != .files, selection: $store.selectedPaths, open: open, inspect: { path in
                state.detailTarget = visible.first(where: { $0.path == path }).map(PathDetailTarget.init(item:)) ?? PathDetailTarget(path: path)
            }, reveal: store.reveal, isUpdating: mode == .list && supportsDirectory && !directoryReady)
                .disabled(store.loading || (mode == .files ? state.filesLoading : supportsDirectory && !directoryReady))
                .opacity(mode == .list && supportsDirectory && directoryResponse == nil ? 0 : 1)
                .overlay {
                    if visible.isEmpty && !store.loading && !state.filesLoading && !state.directory.isLoading {
                        Text(state.directory.error != nil && mode == .list ? "This folder could not be read." : state.filter.isEmpty && mode == .list && supportsDirectory ? "No files or folders to show." : "No matching files in this folder.")
                            .foregroundStyle(.secondary)
                    }
                }
            Divider().opacity(0.35)
            HStack(spacing: 12) {
                if mode == .list { directoryStatus }
                Spacer(minLength: 8)
                Text("Space to include in cleanup").help("Click or use arrow keys to highlight. Space adds or removes highlighted items from cleanup. Return opens a folder or file details.")
            }.font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1)
                .padding(.horizontal, 16).frame(height: 34)
                .task(id: mode == .list ? directoryKey : "inactive") {
                    if mode == .list && supportsDirectory { await loadDirectory() }
                }
        }
    }

    @ViewBuilder private var directoryStatus: some View {
        if !supportsDirectory {
            Text("Small files require an updated engine.")
        } else if state.directory.isLoading {
            Text("Reading folder…")
        } else if let error = state.directory.error {
            Text(error).help(error)
            Button("Retry") { Task { await loadDirectory(force: true) } }.buttonStyle(.plain).foregroundStyle(EbbTheme.tide)
        } else if let response = directoryResponse {
            if response.truncated {
                Text("\(response.items.count.formatted()) of \(response.matched.formatted()) matches · Search to narrow")
                if state.directoryLimit < 5000 {
                    Button("Show more") { state.directoryLimit = min(5000, state.directoryLimit + 2000) }.buttonStyle(.plain).foregroundStyle(EbbTheme.tide)
                }
            } else {
                Text("\(response.items.count.formatted()) \(response.items.count == 1 ? "item" : "items") · Includes small files")
                    .help("Folder and large-file sizes come from the scan. Small-file sizes are checked when this list loads. Size means allocated disk space; cleanup reviews estimate reclaimable space.")
            }
            if response.unreadable > 0 || response.changed > 0 {
                Text("Scan again for changes").help("\(response.unreadable) entries could not be read. \(response.changed) new folders or larger files need a fresh scan.")
            }
        }
    }

    private func open(_ path: String) { Task { await store.openFolder(path) } }
    private func loadDirectory(force: Bool = false) async {
        guard let client = store.client, !store.path.isEmpty else { return }
        await state.loadDirectory(client: client, key: directoryKey, query: DiskFormat.query("/directory", ["path": store.path, "q": state.filter, "limit": String(state.directoryLimit)]), debounce: !state.filter.isEmpty, force: force)
    }

    private func loadFiles() async {
        guard let client = store.client else { return }
        let key = "\(store.resultsRevision)|\(store.status?.last?.id ?? "")|\(store.path)|\(fileMinimum)|\(fileAge)"
        do {
            try await state.loadFiles(client: client, key: key, query: DiskFormat.query("/files", ["path": store.path, "minSize": String(fileMinimum == 1000 ? 1 << 30 : fileMinimum << 20), "olderThanDays": String(fileAge), "limit": "2000"]))
        } catch { if !Task.isCancelled { store.error = error.localizedDescription } }
    }
}
