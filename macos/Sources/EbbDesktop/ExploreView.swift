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
            HStack(spacing: 10) {
                Button { Task { await store.openFolder(URL(fileURLWithPath: store.path).deletingLastPathComponent().path) } } label: { Image(systemName: "arrow.up") }
                    .disabled(atRoot).accessibilityLabel("Parent folder")
                Button("Scan root") { if let root = store.status?.last?.root { Task { await store.openFolder(root) } } }.buttonStyle(EbbButtonStyle(tone: .quiet))
                Image(systemName: "chevron.right").font(.system(size: 9)).foregroundStyle(EbbTheme.muted)
                Text(store.path.isEmpty ? (store.status?.last?.root ?? "No scan") : store.path)
                    .font(EbbTheme.mono(11)).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                Spacer(minLength: 0)
            }.padding(.horizontal, 20).padding(.top, 15).padding(.bottom, 10)
            HStack(spacing: 10) {
                EbbSearchField(prompt: "Filter this folder", text: $state.filter).frame(width: 200)
                Spacer(minLength: 0)
                if graphMode {
                    Picker("Space", selection: $unique) {
                        Text("Allocated").tag(false)
                        Text("Unique").tag(true)
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 165)
                    Picker("Color", selection: $age) {
                        Text("Folders").tag(false)
                        Text("Age").tag(true)
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 140)
                }
                Picker("View", selection: $mode) {
                    ForEach(ExplorerMode.allCases) { item in
                        Image(systemName: item.symbol).tag(item).help(item.rawValue).accessibilityLabel(item.rawValue)
                    }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 210)
            }.padding(.horizontal, 20).padding(.bottom, 14)
            if graphMode, let root = store.slice?.root {
                HStack(alignment: .top, spacing: 14) {
                    EbbCard {
                        Group {
                            switch mode {
                            case .sunburst:
                                SunburstChart(root: root, base: store.path, unique: unique, age: age, now: scanTime, canGoUp: !atRoot, open: open, select: toggle, inspect: { state.inspectedPath = $0 })
                            case .treemap:
                                DiskTreemapView(root: root, base: store.path, unique: unique, age: age, now: scanTime, open: open, select: toggle, inspect: { state.inspectedPath = $0 })
                            case .icicle:
                                IcicleChart(root: root, base: store.path, unique: unique, age: age, now: scanTime, open: open, select: toggle, inspect: { state.inspectedPath = $0 })
                            default: EmptyView()
                            }
                        }.frame(maxWidth: .infinity, maxHeight: .infinity)
                        Text(mode == .sunburst ? "Click a slice to open it; the middle goes back. Right-click to select." : "Click a folder to open it. Right-click to add it to cleanup.")
                            .font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    inspector(root)
                }.padding(.horizontal, 20).padding(.bottom, 14)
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
                fileList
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
        NativeFileTable(items: visible, state: state, contextKey: store.path + "|" + mode.rawValue, selection: $store.selectedPaths, open: open, inspect: { state.inspectedPath = $0 }, reveal: store.reveal)
            .disabled(state.filesLoading && mode == .files)
            .overlay {
                if visible.isEmpty && !store.loading && !state.filesLoading {
                    Text("No matching files in this folder.").foregroundStyle(.secondary)
                }
            }
    }

    private func inspector(_ root: DiskNode) -> some View {
        EbbCard {
            Text(root.name.contains("/") ? URL(fileURLWithPath: root.name).lastPathComponent : root.name).font(EbbTheme.strong(16)).lineLimit(1).truncationMode(.middle)
            Text(DiskFormat.bytes(unique ? root.unique : root.alloc)).font(EbbTheme.number(27)).monospacedDigit()
            Text("\(root.files.formatted()) files · \(unique ? "unique" : "allocated") space").font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
            Button("Folder details") { state.inspectedPath = store.path }
            Divider()
            Text("Inside this folder").font(EbbTheme.strong(12))
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(Array((root.children ?? []).filter { $0.kind < 3 }.enumerated()), id: \.element.id) { index, node in
                        let path = URL(fileURLWithPath: store.path).appendingPathComponent(node.name).path
                        HStack(spacing: 7) {
                            EbbCheckBox(title: "Select \(node.name)", isOn: Binding(get: { store.selectedPaths.contains(path) }, set: { _ in toggle(path) }))
                            Circle().fill(EbbTheme.palette[index % 8]).frame(width: 6, height: 6)
                            Button { if node.kind == 0 { open(path) } else { state.inspectedPath = path } } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(node.name).font(EbbTheme.strong(11)).lineLimit(1).truncationMode(.middle)
                                    Text(DiskFormat.bytes(unique ? node.unique : node.alloc)).font(EbbTheme.body(10)).foregroundStyle(EbbTheme.muted)
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }.frame(width: 260, alignment: .topLeading)
    }

    private func open(_ path: String) { Task { await store.openFolder(path) } }
    private func toggle(_ path: String) {
        store.togglePath(path)
    }

    private func loadFiles() async {
        guard let client = store.client else { return }
        let key = "\(store.resultsRevision)|\(store.status?.last?.id ?? "")|\(store.path)|\(fileMinimum)|\(fileAge)"
        guard state.filesKey != key else { return }
        state.filesLoading = true
        defer { if !Task.isCancelled { state.filesLoading = false } }
        do {
            let response: FilesResponse = try await client.get(DiskFormat.query("/files", ["path": store.path, "minSize": String(fileMinimum == 1000 ? 1 << 30 : fileMinimum << 20), "olderThanDays": String(fileAge), "limit": "2000"]))
            try Task.checkCancellation()
            state.files = response.items
            state.filesKey = key
        } catch { if !Task.isCancelled { store.error = error.localizedDescription } }
    }
}
