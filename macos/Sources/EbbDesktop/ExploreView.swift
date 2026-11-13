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
    private var visible: [FileItem] {
        (mode == .files ? state.files : store.children).filter { state.filter.isEmpty || $0.name.localizedCaseInsensitiveContains(state.filter) }
    }
    private var atRoot: Bool { store.path.isEmpty || store.path == store.status?.last?.root }
    private var scanTime: Double { DiskFormat.timestamp(store.status?.last?.time) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    Button { open(URL(fileURLWithPath: store.path).deletingLastPathComponent().path) } label: { Image(systemName: "chevron.left") }
                        .disabled(atRoot).accessibilityLabel("Parent folder").help("Up one folder")
                    FolderBreadcrumbs(path: store.path, root: store.status?.last?.root ?? store.path, open: open)
                    Spacer(minLength: 15)
                    if let root = store.slice?.root {
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(DiskFormat.bytes(unique && graphMode ? root.unique : root.alloc)).font(EbbTheme.number(22)).monospacedDigit()
                            Text("\(root.files.formatted()) \(root.files == 1 ? "file" : "files")").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                        }
                    }
                }
                HStack(spacing: 10) {
                    ExplorerModePicker(selection: $mode)
                    Spacer(minLength: 0)
                    if graphMode {
                        ExplorerDisplayMenu(unique: $unique, age: $age)
                        ChartExpandButton(chart: .explorer) { store.expandedChart = .explorer }.disabled(store.slice == nil)
                    } else {
                        EbbSearchField(prompt: "Filter this folder", text: $state.filter).frame(width: 200)
                    }
                }
            }.padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 16)
            if graphMode, let root = store.slice?.root {
                HStack(alignment: .top, spacing: 14) {
                    ExplorerChartSurface(store: store, root: root, mode: mode, unique: unique, age: age)
                        .padding(10).frame(maxWidth: .infinity, maxHeight: .infinity)
                    ExploreFolderList(store: store, state: state, root: root, unique: unique, age: age, now: scanTime, open: open)
                }.padding(.horizontal, 22).padding(.bottom, 16)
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
                        Text(state.filesLoading ? "Updating…" : "\(state.files.count) \(state.files.count == 1 ? "file" : "files")").font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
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
        .sheet(isPresented: Binding(get: { state.inspectedPath != nil }, set: { if !$0 { state.inspectedPath = nil } })) {
            if let path = state.inspectedPath { PathDetailView(store: store, path: path) }
        }
    }

    private var fileList: some View {
        NativeFileTable(items: visible, state: state, contextKey: store.path + "|" + mode.rawValue, basePath: store.path, showsFileCount: mode != .files, selection: $store.selectedPaths, open: open, inspect: { state.inspectedPath = $0 }, reveal: store.reveal)
            .disabled(state.filesLoading && mode == .files)
            .overlay {
                if visible.isEmpty && !store.loading && !state.filesLoading {
                    Text("No matching files in this folder.").foregroundStyle(.secondary)
                }
            }
    }

    private func open(_ path: String) { Task { await store.openFolder(path) } }
    private func toggle(_ path: String) {
        store.togglePath(path)
    }

    private func loadFiles() async {
        guard let client = store.client else { return }
        let key = "\(store.resultsRevision)|\(store.status?.last?.id ?? "")|\(store.path)|\(fileMinimum)|\(fileAge)"
        do {
            try await state.loadFiles(client: client, key: key, query: DiskFormat.query("/files", ["path": store.path, "minSize": String(fileMinimum == 1000 ? 1 << 30 : fileMinimum << 20), "olderThanDays": String(fileAge), "limit": "2000"]))
        } catch { if !Task.isCancelled { store.error = error.localizedDescription } }
    }
}
