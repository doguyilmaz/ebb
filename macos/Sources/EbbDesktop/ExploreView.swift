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
    @State private var gallery = false
    @State private var largeFilesRetry = 0
    @State private var directoryRetry = 0
    @State private var savedLocationIssue: SavedLocationIssue?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct DirectoryTaskID: Equatable {
        let query: DirectoryQuery?
        let retry: Int
    }

    private struct LargeFilesTaskID: Equatable {
        let query: LargeFilesQuery?
        let retry: Int
    }

    init(store: EbbStore) {
        self.store = store
        state = store.exploreState
        _savedLocationIssue = State(initialValue: store.liveScan.savedLocationIssue)
    }

    private var graphMode: Bool { mode != .list && mode != .files }
    private var root: DiskNode? {
        let chart = store.browseChartSlice
        if graphMode || FilePathKey.matches(chart?.path, path) { return chart?.root }
        return store.cachedBrowseRoot(at: path)
    }
    // A chart can arrive while the native list still displays the previous folder.
    private var path: String { fileResultsReady ? targetPath : (retainedFilePath ?? store.browsePath) }
    private var targetPath: String { store.browseTargetPath }
    private var supportsDirectory: Bool { store.engineCapabilities.contains("directory-list-v1") }
    private var sourceIssue: SavedLocationIssue? {
        guard let savedLocationIssue, savedLocationIssue.root == store.status?.last?.root else { return nil }
        return savedLocationIssue
    }
    private var liveDirectoryIssue: SavedLocationIssue? { supportsDirectory ? sourceIssue : nil }
    private var viewingSavedList: Bool {
        guard mode == .list, let scope = store.directoryScope else { return false }
        return supportsDirectory && state.recordedDirectory == scope
    }
    private var directoryQuery: DirectoryQuery? { store.directoryQuery(mode: mode) }
    private var directoryResponse: DirectoryListing? { state.directory.response(for: directoryQuery) }
    private var directoryError: String? { state.directory.error(for: directoryQuery) }
    private var supportsFileKinds: Bool { store.engineCapabilities.contains("large-file-kinds-v1") }
    private var fileKind: LargeFileKind { supportsFileKinds ? state.largeFileKind : .all }
    private var largeFilesQuery: LargeFilesQuery? {
        guard mode == .files, store.expandedChart == nil, !targetPath.isEmpty,
              let last = store.status?.last, let client = store.client else { return nil }
        return LargeFilesQuery(path: targetPath, scanID: last.id, revision: store.resultsRevision, client: ObjectIdentifier(client),
                               minimumBytes: fileMinimum == 1000 ? 1 << 30 : fileMinimum << 20, olderThanDays: fileAge, kind: fileKind)
    }
    private var largeFiles: [FileItem]? { state.largeFiles.items(for: largeFilesQuery) }
    private var retainedFilePath: String? {
        if let query = directoryQuery, let verified = state.lastVerifiedDirectory, query.sharesScope(with: verified) {
            return verified.path
        }
        if let query = largeFilesQuery, let verified = state.cachedLargeFiles?.query,
           query.scanID == verified.scanID, query.revision == verified.revision, query.client == verified.client,
           query.minimumBytes == verified.minimumBytes, query.olderThanDays == verified.olderThanDays, query.kind == verified.kind {
            return verified.path
        }
        return nil
    }
    private var fileResultsReady: Bool { mode == .files ? largeFiles != nil : directoryResponse != nil }
    private var fileReadError: String? {
        mode == .files ? state.largeFiles.failure(for: largeFilesQuery) : directoryError
    }
    private var keepsEarlierFileFolder: Bool {
        guard !fileResultsReady, let retainedFilePath, !FilePathKey.matches(retainedFilePath, targetPath) else { return false }
        return !state.directory.sourceChanged(for: directoryQuery)
    }
    private var fileReadPendingForAnotherFolder: Bool {
        keepsEarlierFileFolder && fileReadError == nil
    }
    private var waitingForFileRows: Bool {
        !fileResultsReady && fileReadError == nil && !keepsEarlierFileFolder
    }
    private var fileOpeningFailure: ExplorerFolderFailure? {
        guard keepsEarlierFileFolder, let fileReadError else { return nil }
        return ExplorerFolderFailure(path: targetPath, message: fileReadError)
    }
    private var visible: [FileItem] {
        guard fileResultsReady else { return [] }
        return (mode == .files ? state.visibleLargeFiles(for: largeFilesQuery) : state.visibleDirectoryItems(for: directoryQuery)) ?? []
    }
    private var atRoot: Bool { path.isEmpty || FilePathKey.matches(path, store.status?.last?.root) }
    private var scanTime: Double { DiskFormat.timestamp(store.status?.last?.time) }

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { geometry in
                let inspectorWidth = StorageWorkspaceLayout.inspectorWidth(in: geometry.size.width)
                VStack(spacing: 0) {
                    ZStack {
                        if graphMode {
                            chartWorkspace(inspectorWidth: inspectorWidth)
                                .transition(EbbMotion.enter(reduceMotion: reduceMotion))
                        } else {
                            VStack(spacing: 0) {
                                if mode == .files { largeFileFilters }
                                fileList.frame(maxHeight: .infinity)
                            }.padding(.top, 5).modifier(StorageWorkspacePanel())
                                .transition(EbbMotion.enter(reduceMotion: reduceMotion))
                        }
                    }
                    workspaceFooter(inspectorWidth: inspectorWidth)
                }
            }
        }.padding(.horizontal, StorageWorkspaceLayout.inset).padding(.bottom, StorageWorkspaceLayout.bottomInset)
        .onChange(of: mode) { _ in state.cancelDirectoryEntryRead() }
        .onReceive(store.liveScan.$savedLocationIssue) { savedLocationIssue = $0 }
    }

    private var header: some View {
        VStack(spacing: 8) {
            HStack(spacing: 14) {
                ExplorerParentButton(path: path, parent: parentPath, open: open)
                VStack(alignment: .leading, spacing: 5) {
                    Text(path.isEmpty ? "Browse" : DiskFormat.locationName(path))
                        .font(EbbTheme.title).lineLimit(1).truncationMode(.middle).help(path)
                    Group {
                        if !atRoot { FolderBreadcrumbs(path: path, root: store.status?.last?.root ?? path, open: open) }
                        else { Color.clear.accessibilityHidden(true) }
                    }.frame(height: 20)
                }.frame(maxWidth: .infinity, alignment: .leading)
                folderTotals
            }.frame(height: 52)
            HStack(spacing: 10) {
                ExplorerModePicker(selection: $mode).fixedSize(horizontal: true, vertical: false)
                if graphMode {
                    let opening = store.expandedChart == nil ? store.cancellableBrowseOpening : nil
                    ExplorerNavigationFeedback(path: root != nil ? store.pendingFolderPath : nil,
                        failure: root != nil ? state.folderFailure : nil, retry: open,
                        staleMapPath: store.browseChartIsStale ? path : nil, isLoading: store.loading,
                        stayHere: opening.map { request in { store.cancelBrowseOpening(request) } })
                    ExplorerDisplayMenu(unique: $unique, age: $age)
                    ChartExpandButton(chart: .explorer) { store.expandedChart = .explorer }.disabled(root == nil)
                } else {
                    fileNavigationControls
                }
            }.frame(height: 36)
        }.padding(.bottom, 6).frame(height: StorageWorkspaceLayout.headerHeight)
    }

    private var fileNavigationControls: some View {
        let failure = fileOpeningFailure
        let stayHere = stayInDisplayedFileFolder
        return ZStack(alignment: .trailing) {
            HStack(spacing: 10) {
                ExplorerNavigationFeedback(path: fileReadPendingForAnotherFolder ? targetPath : nil,
                    failure: nil, retry: retryFileOpening, stayHere: stayHere, isFileFailure: true)
                fileSearchField
            }
            .opacity(failure == nil ? 1 : 0)
            .allowsHitTesting(failure == nil)
            .accessibilityHidden(failure != nil)
            if let failure {
                ExplorerNavigationFeedback(path: nil, failure: failure, retry: retryFileOpening,
                    stayHere: stayHere, isFileFailure: true)
            }
        }
    }

    private var fileSearchField: some View {
        let folder = path
        return EbbSearchField(prompt: "Filter this folder", text: Binding(
            get: { state.fileFilter(at: folder) },
            set: { value in
                guard FilePathKey.matches(path, folder), FilePathKey.matches(targetPath, folder) else { return }
                state.setFileFilter(value, at: folder)
            }))
            .id(FilePathKey(path: folder)).frame(width: 200).disabled(folder.isEmpty || !FilePathKey.matches(folder, targetPath))
    }

    private var stayInDisplayedFileFolder: (() -> Void)? {
        guard keepsEarlierFileFolder, let displayed = retainedFilePath else { return nil }
        let destination = targetPath
        let request = store.pages.request
        let directory = directoryQuery
        let files = largeFilesQuery
        return {
            guard keepsEarlierFileFolder, FilePathKey.matches(retainedFilePath, displayed), FilePathKey.matches(targetPath, destination),
                  directoryQuery == directory, largeFilesQuery == files,
                  store.stayInBrowseFileFolder(displayed, cancelling: destination, request: request) else { return }
            if let restored = directoryQuery { state.restoreDirectoryAfterCancelling(to: restored) }
            if let restored = largeFilesQuery { state.restoreLargeFilesAfterCancelling(to: restored) }
        }
    }

    private func retryFileOpening(_ destination: String) {
        guard FilePathKey.matches(fileOpeningFailure?.path, destination) else { return }
        if mode == .files { largeFilesRetry &+= 1 }
        else { directoryRetry &+= 1 }
    }

    private var parentPath: String? {
        guard let scanRoot = store.status?.last?.root else { return nil }
        return FolderBreadcrumb.parent(path: path, root: scanRoot)
    }

    private var folderTotals: some View {
        let snapshot = atRoot ? store.status?.last : nil
        let bytes = unique && graphMode ? root?.unique : root?.alloc ?? snapshot?.scanned
        let count = root?.files ?? snapshot?.files
        return VStack(alignment: .trailing, spacing: 4) {
            Text(bytes.map(DiskFormat.bytes) ?? "—").font(EbbTheme.number)
                .accessibilityLabel(bytes.map(DiskFormat.bytes) ?? "Space unknown")
            let fileCount = count.map { "\($0.formatted()) \($0 == 1 ? "file" : "files")" }
            let prefix = sourceIssue == nil && !viewingSavedList ? "" : "Saved scan · "
            Text(prefix + (fileCount ?? "—"))
                .font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                .accessibilityLabel(prefix + (fileCount ?? "File count unknown"))
                .help(sourceIssue?.title ?? "Files in this scan")
        }.lineLimit(1).opacity(store.status?.last == nil ? 0 : 1).accessibilityHidden(store.status?.last == nil)
    }

    private func chartWorkspace(inspectorWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            Group {
                if let root {
                    ExplorerChartSurface(store: store, root: root, base: path, mode: mode, unique: unique, age: age,
                        revision: store.browseChartRevision)
                } else {
                    folderPlaceholder
                }
            }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
            WorkspaceDivider(axis: .vertical)
            let folder = path, revision = store.browseChartRevision
            ExploreFolderList(store: store, state: state, root: root, mode: mode, unique: unique, age: age, now: scanTime,
                              allowsLiveFileActions: sourceIssue == nil) { destination in
                Task { if store.canUseBrowseChart(at: folder, revision: revision) { await store.openFolder(destination) } }
            }
                .frame(width: inspectorWidth).disabled(store.browseChartIsStale)
        }.frame(maxHeight: .infinity).modifier(StorageWorkspacePanel())
    }

    private func workspaceFooter(inspectorWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            if graphMode {
                ExplorerChartFooter(root: root, path: path, mode: mode, unique: unique, age: age, now: scanTime,
                    parent: store.browseParentPath, hover: state.mapHover, open: open)
                    .padding(.trailing, 16)
            } else {
                fileFooterStatus
            }
            HStack(spacing: 12) {
                if graphMode {
                    Button { state.detailTarget = PathDetailTarget(path: path) } label: {
                        Label("Folder details", systemImage: "info.circle").font(.system(size: 13, weight: .medium))
                    }.buttonStyle(.borderless).foregroundStyle(root == nil ? EbbTheme.muted : EbbTheme.tide)
                        .disabled(root == nil || store.browseChartIsStale).fixedSize()
                    Spacer(minLength: 0)
                }
                BrowseSelectionReview(store: store, needsLocation: sourceIssue != nil, allowsReview: {
                    !viewingSavedList && (mode != .list || !supportsDirectory || fileResultsReady)
                })
            }.frame(minWidth: graphMode ? inspectorWidth - 16 : nil, alignment: .trailing).fixedSize(horizontal: true, vertical: false)
        }.padding(.horizontal, 8).frame(height: StorageWorkspaceLayout.footerHeight)
    }

    @ViewBuilder private var folderPlaceholder: some View {
        if let failure = state.folderFailure {
            VStack(spacing: 10) {
                Image(systemName: "folder.badge.questionmark").font(.system(size: 23)).foregroundStyle(EbbTheme.muted)
                Text("Couldn’t read this folder").font(EbbTheme.heading)
                Button("Retry") { open(failure.path) }.help(failure.message)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if store.status?.last != nil {
            ProgressView("Reading folder…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 10) {
                Image(systemName: "internaldrive").font(.system(size: 23)).foregroundStyle(EbbTheme.muted)
                Text("No scan yet").font(EbbTheme.heading)
                Text("Choose a location in Storage to see what takes up space.").foregroundStyle(EbbTheme.secondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var fileList: some View {
        let query = directoryQuery
        let recorded = viewingSavedList
        let items = visible
        return Group {
            if mode == .files, gallery, let query = largeFilesQuery {
                LargeFileGallery(items: items, allowsLive: fileResultsReady && store.canUseSavedLocation,
                                 selection: $store.selectedPaths) { item in
                    guard largeFilesQuery == query, items.sharesFileStorage(with: visible) else { return }
                    state.detailTarget = PathDetailTarget(item: item, recorded: !store.canUseSavedLocation || item.usesRecordedDetails)
                }.id(query)
            } else {
                NativeFileTable(items: items, state: state, contextKey: path + "|" + mode.rawValue, basePath: path,
                    filter: state.fileFilter(at: path), showsFileCount: mode != .files, selection: $store.selectedPaths, open: open, inspect: { item in
                    guard recorded == viewingSavedList, items.sharesFileStorage(with: visible) else { return }
                    state.detailTarget = PathDetailTarget(item: item, recorded: recorded)
                }, reveal: store.revealSavedPath, isUpdating: !fileResultsReady,
                    showsRows: fileResultsReady || keepsEarlierFileFolder || state.directory.hasRetainedRows(for: query),
                    allowsLiveFileActions: { !recorded && !viewingSavedList && store.canUseSavedLocation }, directoryQuery: query)
            }
        }
            .disabled(!fileResultsReady)
            .overlay { fileListFeedback }
            .task(id: DirectoryTaskID(query: query, retry: directoryRetry)) {
                guard let query, let client = store.client else {
                    state.cancelDirectoryEntryRead()
                    return
                }
                await state.loadDirectory(client: client, query: query)
                if state.directory.sourceChanged(for: query), !Task.isCancelled, directoryQuery == query,
                   store.section == .explore, store.client === client, store.currentSavedLocationIssue == nil {
                    // A nested folder can be unavailable on its own. Verify the
                    // saved root before restricting actions for the whole scan.
                    store.checkSavedLocation(on: client)
                }
                guard directoryQuery == query, state.directory.response(for: query) != nil else { return }
                store.presentBrowseFolder(query.path, from: client, scanID: query.scanID)
            }
    }

    @ViewBuilder private var fileListFeedback: some View {
        if store.status?.last == nil {
            folderPlaceholder
        } else if fileOpeningFailure != nil {
            // The old table stays in place with recovery in the header.
            EmptyView()
        } else if mode == .files {
            if let error = state.largeFiles.failure(for: largeFilesQuery) {
                fileReadFailure(title: "Couldn’t read large files", message: error) { largeFilesRetry &+= 1 }
            } else if fileResultsReady && visible.isEmpty {
                if state.fileFilter(at: path).isEmpty, fileMinimum > 1 || fileAge > 0 || fileKind != .all {
                    VStack(spacing: 10) {
                        Text(fileKind == .all ? "No files match the size and age filters." : "No files match these filters.").foregroundStyle(EbbTheme.secondary)
                        Button(fileKind == .all ? "Show all sizes and ages" : "Reset filters") {
                            state.largeFileKind = .all
                            fileMinimum = 1
                            fileAge = 0
                        }
                    }
                } else {
                    Text("No matching files in this folder.").foregroundStyle(EbbTheme.secondary)
                }
            }
        } else if !viewingSavedList && (liveDirectoryIssue != nil || state.directory.sourceChanged(for: directoryQuery)) {
            liveLocationFeedback
        } else if let error = directoryError {
            fileReadFailure(title: viewingSavedList ? "Couldn’t read the saved list" : "Couldn’t read this folder",
                            message: error) { directoryRetry &+= 1 }
        } else if fileResultsReady && visible.isEmpty {
            Text(state.fileFilter(at: path).isEmpty ? "No files or folders to show." : "No matching files in this folder.")
                .foregroundStyle(EbbTheme.secondary)
        }
    }

    private var liveLocationFeedback: some View {
        VStack(spacing: 12) {
            Text(liveDirectoryIssue?.title ?? "Live list unavailable").font(EbbTheme.heading)
            Text(liveDirectoryIssue?.recoveryAdvice ?? "Open the list or map recorded in your scan.")
                .foregroundStyle(EbbTheme.secondary).multilineTextAlignment(.center)
            HStack(spacing: 12) {
                openSavedListButton
                Button("View saved map") { mode = .sunburst }
                if liveDirectoryIssue?.canRecheck == true, store.engineCapabilities.contains("bound-scan-root-v1") {
                    SavedLocationRetryButton(live: store.liveScan, recheck: store.recheckSavedLocation)
                } else if liveDirectoryIssue == nil {
                    Button("Choose location…") { store.showStoragePicker = true }
                }
            }
        }.padding(.horizontal, 20)
    }

    private var openSavedListButton: some View {
        Button("View saved list") {
            guard mode == .list, supportsDirectory, let scope = store.directoryScope else { return }
            state.recordedDirectory = scope
        }
        .buttonStyle(EbbButtonStyle(tone: .primary))
        .accessibilityIdentifier("browse.view-saved-list")
    }

    private func fileReadFailure(title: String, message: String, retry: @escaping () -> Void) -> some View {
        let current = path
        let destination = targetPath
        let canStay = !current.isEmpty && !FilePathKey.matches(current, destination)
        return VStack(spacing: 12) {
            Text(canStay ? "Couldn’t open " + DiskFormat.locationName(destination) : title)
                .font(EbbTheme.heading).lineLimit(1).truncationMode(.middle).help(destination)
            HStack(spacing: 12) {
                if canStay {
                    Button("Stay here") { open(current) }
                        .buttonStyle(.borderless)
                        .accessibilityHint("Return to " + DiskFormat.locationName(current))
                }
                Button("Retry", action: retry).help(message)
                if mode == .list && supportsDirectory && !viewingSavedList { openSavedListButton }
            }
        }.padding(.horizontal, 20)
    }

    private var largeFileFilters: some View {
        let query = largeFilesQuery
        return HStack(spacing: 12) {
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
            if supportsFileKinds {
                Picker("File type", selection: $state.largeFileKind) {
                    ForEach(LargeFileKind.allCases, id: \.self) { Text($0.title).tag($0) }
                }.labelsHidden().frame(width: 190).help("Match file extensions before sorting the largest files")
            }
            Spacer()
            Picker("View", selection: $gallery) {
                Image(systemName: "list.bullet").accessibilityLabel("List").tag(false)
                Image(systemName: "square.grid.2x2").accessibilityLabel("Gallery").tag(true)
            }.pickerStyle(.segmented).labelsHidden().frame(width: 76)
                .help("Switch between the list and local photo and video previews")
            if fileResultsReady, let largeFiles {
                Text("\(largeFiles.count) \(largeFiles.count == 1 ? "file" : "files")")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
            }
        }.padding(.horizontal, 20).frame(height: 48)
            .task(id: LargeFilesTaskID(query: query, retry: largeFilesRetry)) {
                guard let query, let client = store.client else { return }
                await state.loadLargeFiles(client: client, query: query)
                guard query.revision == store.resultsRevision, state.largeFiles.items(for: query) != nil else { return }
                store.presentBrowseFolder(query.path, from: client, scanID: query.scanID)
            }
    }

    private var fileFooterStatus: some View {
        let showSelectionHint = !viewingSavedList && sourceIssue == nil && fileResultsReady &&
            !visible.isEmpty && store.selectedPaths.isEmpty && store.selectedFindings.isEmpty
        return HStack(spacing: 12) {
            if mode == .list {
                directoryStatus
            } else if largeFilesQuery != nil && waitingForFileRows {
                Text("Reading large files…")
            }
            Spacer(minLength: 8)
            if !viewingSavedList, sourceIssue == nil, fileResultsReady {
                BrowseHiddenSelection(checked: store.selectedPaths, items: store.selectedPaths.isEmpty ? [] : visible) { path in
                    // Unchecking never adds a path, even if the draft changed while the popover was open.
                    store.selectedPaths.remove(path)
                }
                .layoutPriority(1)
            }
            if showSelectionHint {
                Label("Tick files to remove them", systemImage: "checkmark.square")
                    .help("Click a checkbox or press Space on a highlighted row. Return opens a folder or file details.")
            }
            Spacer(minLength: 8).frame(maxWidth: 8)
        }.font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1)
    }

    @ViewBuilder private var directoryStatus: some View {
        if viewingSavedList {
            Text(directoryQuery != nil && waitingForFileRows
                 ? "Reading saved list…" : "Saved list").fontWeight(.medium)
                .help("Shows the items recorded in the scan. Folded small files are grouped into their folders.")
                .accessibilityIdentifier("browse.saved-list-status")
            if liveDirectoryIssue == nil {
                Button("Try live list") { state.recordedDirectory = nil }
                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                    .accessibilityIdentifier("browse.try-live-list")
            } else if liveDirectoryIssue?.canRecheck == true, store.engineCapabilities.contains("bound-scan-root-v1") {
                SavedLocationRetryButton(live: store.liveScan, recheck: store.recheckSavedLocation)
            }
        } else if !supportsDirectory {
            if directoryQuery != nil && waitingForFileRows {
                Text("Reading saved list…")
            } else {
                Text("Small files require an updated engine.")
            }
        } else if fileOpeningFailure != nil {
            openSavedListButton
        } else if !fileResultsReady, state.directory.hasRetainedRows(for: directoryQuery) {
            Text("Updating file list…").help("The previous results stay visible while the new list loads.")
        } else if directoryQuery != nil && waitingForFileRows {
            Text("Reading folder…")
        } else if fileResultsReady, case .live(let response) = directoryResponse {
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
                Text("Scan again for changes").help("\(response.unreadable) entries could not be read. \(response.changed) items differ from the saved scan.")
            }
        }
    }

    private func open(_ path: String) { Task { await store.openFolder(path) } }
}
