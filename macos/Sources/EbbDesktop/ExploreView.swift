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
    @State private var largeFilesRetry = 0

    private struct LargeFilesTaskID: Equatable {
        let query: LargeFilesQuery?
        let retry: Int
    }

    init(store: EbbStore) {
        self.store = store
        state = store.exploreState
    }

    private var graphMode: Bool { mode != .list && mode != .files }
    private var root: DiskNode? { store.slice?.root }
    private var path: String { store.browsePath }
    private var supportsDirectory: Bool { store.engineCapabilities.contains("directory-list-v1") }
    private var usesDirectoryList: Bool { mode == .list && supportsDirectory }
    private var directoryResponse: DirectoryResponse? { state.directory.response.flatMap { $0.path == path ? $0 : nil } }
    private var directoryKey: String { "\(store.resultsRevision)|\(store.status?.last?.id ?? "")|\(path)|\(state.filter)|\(state.directoryLimit)" }
    private var directoryReady: Bool {
        if case .loaded(let key, _) = state.directory { return key == directoryKey && directoryResponse != nil }
        return false
    }
    private var directoryError: String? {
        if case .failed(let key, let message) = state.directory, key == directoryKey { return message }
        return nil
    }
    private var largeFilesQuery: LargeFilesQuery? {
        guard !path.isEmpty, let last = store.status?.last, let client = store.client else { return nil }
        return LargeFilesQuery(path: path, scanID: last.id, revision: store.resultsRevision, client: ObjectIdentifier(client),
                               minimumBytes: fileMinimum == 1000 ? 1 << 30 : fileMinimum << 20, olderThanDays: fileAge)
    }
    private var largeFiles: [FileItem]? { state.largeFiles.items(for: largeFilesQuery) }
    private var fileTableEnabled: Bool {
        let currentFolder = store.pendingFolderPath == nil || store.pendingFolderPath == path
        if usesDirectoryList {
            return directoryReady && currentFolder
        }
        if mode == .files { return largeFiles != nil && currentFolder }
        return !store.loading
    }
    private var visible: [FileItem] {
        if usesDirectoryList { return directoryResponse?.items ?? [] }
        return (mode == .files ? largeFiles ?? [] : store.children).filter { state.filter.isEmpty || $0.name.localizedCaseInsensitiveContains(state.filter) }
    }
    private var atRoot: Bool { path.isEmpty || path == store.status?.last?.root }
    private var canGoUp: Bool {
        guard !atRoot else { return false }
        if usesDirectoryList { return fileTableEnabled }
        return root != nil || (mode == .files && largeFiles != nil)
    }
    private var scanTime: Double { DiskFormat.timestamp(store.status?.last?.time) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if graphMode {
                GeometryReader { geometry in
                    let inspectorWidth = StorageWorkspaceLayout.inspectorWidth(in: geometry.size.width)
                    VStack(spacing: 0) {
                        chartWorkspace(inspectorWidth: inspectorWidth)
                        chartFooter(inspectorWidth: inspectorWidth)
                    }
                }
            } else {
                VStack(spacing: 0) {
                    if mode == .files { largeFileFilters }
                    fileList.frame(maxHeight: .infinity)
                }.padding(.top, 5).modifier(StorageWorkspacePanel())
                fileFooter
            }
        }.padding(.horizontal, StorageWorkspaceLayout.inset).padding(.bottom, StorageWorkspaceLayout.bottomInset)
        .sheet(item: $state.detailTarget) { target in
            PathDetailView(store: store, target: target).id(target.id)
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            HStack(spacing: 14) {
                Button { open(URL(fileURLWithPath: path).deletingLastPathComponent().path) } label: { Label("Up", systemImage: "arrow.up") }
                    .disabled(!canGoUp)
                    .accessibilityLabel("Parent folder").help("Up one folder (⌘↑)")
                    .keyboardShortcut(.upArrow, modifiers: .command)
                VStack(alignment: .leading, spacing: 5) {
                    Text(path.isEmpty ? "Browse" : DiskFormat.locationName(path))
                        .font(.system(size: 23, weight: .semibold)).lineLimit(1).truncationMode(.middle).help(path)
                    if !atRoot { FolderBreadcrumbs(path: path, root: store.status?.last?.root ?? path, open: open) }
                }.frame(maxWidth: .infinity, alignment: .leading)
                folderTotals
            }.frame(height: 52)
            HStack(spacing: 10) {
                ExplorerModePicker(selection: $mode).fixedSize(horizontal: true, vertical: false)
                ExplorerNavigationFeedback(path: root == nil ? nil : store.pendingFolderPath)
                if graphMode {
                    ExplorerDisplayMenu(unique: $unique, age: $age)
                    ChartExpandButton(chart: .explorer) { store.expandedChart = .explorer }.disabled(root == nil)
                } else {
                    EbbSearchField(prompt: "Filter this folder", text: $state.filter, appearance: .browse)
                        .frame(width: 200, height: BrowseSearchControl.height)
                }
            }.frame(height: 36)
        }.padding(.bottom, 6).frame(height: StorageWorkspaceLayout.headerHeight)
    }

    private var folderTotals: some View {
        let snapshot = atRoot ? store.status?.last : nil
        let bytes = unique && graphMode ? root?.unique : root?.alloc ?? snapshot?.scanned
        let count = root?.files ?? snapshot?.files
        return VStack(alignment: .trailing, spacing: 4) {
            Text(bytes.map(DiskFormat.bytes) ?? "—").font(EbbTheme.number(22)).monospacedDigit()
                .accessibilityLabel(bytes.map(DiskFormat.bytes) ?? "Space unknown")
            Text(count.map { "\($0.formatted()) \($0 == 1 ? "file" : "files")" } ?? "—")
                .font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                .accessibilityLabel(count.map { "\($0.formatted()) \($0 == 1 ? "file" : "files")" } ?? "File count unknown")
        }.lineLimit(1).opacity(store.status?.last == nil ? 0 : 1).accessibilityHidden(store.status?.last == nil)
    }

    private func chartWorkspace(inspectorWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            Group {
                if let root {
                    ExplorerChartSurface(store: store, root: root, mode: mode, unique: unique, age: age)
                } else {
                    folderPlaceholder
                }
            }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
            WorkspaceDivider(axis: .vertical)
            ExploreFolderList(store: store, state: state, root: root, unique: unique, age: age, now: scanTime, open: open)
                .frame(width: inspectorWidth)
        }.frame(maxHeight: .infinity).modifier(StorageWorkspacePanel())
    }

    private func chartFooter(inspectorWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            ExplorerChartFooter(root: root, path: path, mode: mode, unique: unique, age: age, now: scanTime, canGoUp: !atRoot, hover: state.mapHover)
                .padding(.horizontal, 8)
            Button { state.detailTarget = PathDetailTarget(path: path) } label: {
                Label("Folder details", systemImage: "info.circle").font(.system(size: 13, weight: .medium))
            }.buttonStyle(.borderless).foregroundStyle(root == nil ? EbbTheme.muted : EbbTheme.blue)
                .disabled(root == nil).padding(.horizontal, 8).frame(width: inspectorWidth, alignment: .trailing)
        }.frame(height: StorageWorkspaceLayout.footerHeight)
    }

    @ViewBuilder private var folderPlaceholder: some View {
        if let failure = state.folderFailure {
            VStack(spacing: 10) {
                Image(systemName: "folder.badge.questionmark").font(.system(size: 23)).foregroundStyle(EbbTheme.muted)
                Text("Couldn’t read this folder").font(EbbTheme.strong(16))
                Button("Retry") { open(failure.path) }.help(failure.message)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if store.status?.last != nil {
            ProgressView("Reading folder…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 10) {
                Image(systemName: "internaldrive").font(.system(size: 23)).foregroundStyle(EbbTheme.muted)
                Text("No scan yet").font(EbbTheme.strong(16))
                Text("Choose a location in Storage to see what takes up space.").foregroundStyle(EbbTheme.secondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var fileList: some View {
        let isUpdating = (usesDirectoryList && !directoryReady) || (mode == .files && largeFiles == nil)
        let showsRows = mode == .files ? largeFiles != nil : !usesDirectoryList || directoryResponse != nil
        return NativeFileTable(items: visible, state: state, contextKey: path + "|" + mode.rawValue, basePath: path, showsFileCount: mode != .files, selection: $store.selectedPaths, open: open, inspect: { path in
            state.detailTarget = visible.first(where: { $0.path == path }).map(PathDetailTarget.init(item:)) ?? PathDetailTarget(path: path)
        }, reveal: store.reveal, isUpdating: isUpdating, showsRows: showsRows)
            .disabled(!fileTableEnabled)
            .overlay { fileListFeedback }
            .task(id: usesDirectoryList ? directoryKey : nil) {
                if usesDirectoryList { await loadDirectory() }
            }
    }

    @ViewBuilder private var fileListFeedback: some View {
        if store.status?.last == nil {
            folderPlaceholder
        } else if mode == .files {
            if let error = state.largeFiles.failure(for: largeFilesQuery) {
                VStack(spacing: 10) {
                    Text("Couldn’t read large files").font(EbbTheme.strong(16))
                    Button("Retry") { largeFilesRetry &+= 1 }.help(error)
                }
            } else if largeFiles == nil {
                ProgressView("Reading large files…")
            } else if visible.isEmpty {
                Text("No matching files in this folder.").foregroundStyle(EbbTheme.secondary)
            }
        } else if usesDirectoryList {
            if directoryError != nil {
                Text("This folder could not be read.").foregroundStyle(EbbTheme.secondary)
            } else if visible.isEmpty {
                if directoryReady {
                    Text(state.filter.isEmpty ? "No files or folders to show." : "No matching files in this folder.")
                        .foregroundStyle(EbbTheme.secondary)
                } else {
                    ProgressView("Reading folder…")
                }
            }
        } else if visible.isEmpty {
            if state.folderFailure != nil {
                folderPlaceholder
            } else if store.loading || root == nil {
                ProgressView("Reading folder…")
            } else {
                Text("No matching files in this folder.").foregroundStyle(EbbTheme.secondary)
            }
        }
    }

    private var largeFileFilters: some View {
        HStack(spacing: 12) {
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
            if let largeFiles {
                Text("\(largeFiles.count) \(largeFiles.count == 1 ? "file" : "files")")
                    .font(EbbTheme.body(13)).foregroundStyle(EbbTheme.muted)
            }
        }.padding(.horizontal, 20).frame(height: 48)
            .task(id: LargeFilesTaskID(query: largeFilesQuery, retry: largeFilesRetry)) {
                guard let query = largeFilesQuery, let client = store.client else { return }
                await state.loadLargeFiles(client: client, query: query)
            }
    }

    private var fileFooter: some View {
        let showSelectionHint = mode != .files || (fileTableEnabled && !visible.isEmpty)
        return HStack(spacing: 12) {
            if mode == .list { directoryStatus }
            Spacer(minLength: 8)
            Text("Space to include in cleanup").help("Click or use arrow keys to highlight. Space adds or removes highlighted items from cleanup. Return opens a folder or file details.")
                .opacity(showSelectionHint ? 1 : 0).accessibilityHidden(!showSelectionHint)
        }.font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1)
            .padding(.horizontal, 8).frame(height: StorageWorkspaceLayout.footerHeight)
    }

    @ViewBuilder private var directoryStatus: some View {
        if !supportsDirectory {
            Text("Small files require an updated engine.")
        } else if state.directory.isLoading {
            Text("Reading folder…")
        } else if let error = directoryError {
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
        guard let client = store.client, store.status?.last != nil, !path.isEmpty else { return }
        await state.loadDirectory(client: client, key: directoryKey, query: DiskFormat.query("/directory", ["path": path, "q": state.filter, "limit": String(state.directoryLimit)]), debounce: !state.filter.isEmpty, force: force)
    }

}
