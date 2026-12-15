import EbbCore
import Foundation

extension EbbStore {
    var cleanupReviewScope: CleanupReviewScope {
        CleanupReviewScope(revision: resultsRevision, readID: findingsState.read.id, scanID: findingsState.read.scanID, filter: findingsState.filter, safety: findingsState.safety,
                           category: findingCategory, showIgnored: findingsState.showIgnored, outcome: findingsState.outcome,
                           selectedIDs: findingsState.showsSelection ? selectedFindings : nil)
    }

    var cleanupFindingsAreCurrent: Bool {
        let read = findingsState.read
        if let scanID = read.scanID, scanID != status?.last?.id { return false }
        return status?.last == nil || (read.revision == resultsRevision &&
                                      (!findingsState.showIgnored || read.includesIgnored))
    }

    var canReviewCleanupFindings: Bool {
        canAnnotateCleanupFindings && canUseSavedLocation
    }

    var canAnnotateCleanupFindings: Bool {
        cleanupFindingsAreCurrent && findingsState.read.error == nil && client != nil
    }

    func setCleanupFinding(_ id: String, selected: Bool, inspection: String, scope: CleanupReviewScope, client: EbbClient) {
        guard section == .findings, findingsState.inspectedKey == inspection, self.client === client,
              cleanupReviewScope == scope, canReviewCleanupFindings, !working, !loading,
              findings.contains(where: { $0.id == id && $0.canReview }) else { return }
        if selected { selectedFindings.insert(id) }
        else { selectedFindings.remove(id) }
    }

    func acceptCleanupFindings(_ response: FindingsResponse, includesIgnored: Bool) {
        findingsState.all = response.findings
        findings = response.findings.filter { !$0.ignored }
        reclaimable = response.reclaimable
        if !selectedFindings.isEmpty {
            let valid = selectedFindings.intersection(findings.lazy.filter(\.canReview).map(\.id))
            if valid != selectedFindings { selectedFindings = valid }
        }
        findingsState.read = .init(revision: resultsRevision, scanID: response.scanId, includesIgnored: includesIgnored)
    }

    var browsePath: String {
        if let slice, slice.root != nil { return slice.path }
        if !path.isEmpty { return path }
        return pendingFolderPath ?? exploreState.folderFailure?.path ?? status?.last?.root ?? ""
    }

    var browseTargetPath: String {
        pendingFolderPath ?? exploreState.folderFailure?.path ?? browsePath
    }

    var directoryScope: ExploreState.RecordedDirectoryScope? {
        guard let saved = status?.last, let client else { return nil }
        return .init(scanID: saved.id, client: ObjectIdentifier(client))
    }

    func directoryQuery(mode: ExplorerMode) -> DirectoryQuery? {
        guard mode == .list, expandedChart == nil, let scope = directoryScope else { return nil }
        let folder = browseTargetPath
        guard !folder.isEmpty else { return nil }
        let live = engineCapabilities.contains("directory-list-v1") && exploreState.recordedDirectory != scope
        guard !live || currentSavedLocationIssue == nil else { return nil }
        let source: DirectoryQuery.Source = live
            ? .live(filter: exploreState.fileFilter(at: folder), limit: exploreState.directoryLimit) : .scanned
        return DirectoryQuery(path: folder, scanID: scope.scanID, revision: exploreState.directoryRevision, client: scope.client, source: source)
    }

    func selectSidebarSection(_ destination: SidebarSection, browseMode: ExplorerMode) {
        guard destination != section else { return }
        section = destination
        if destination == .apps, appsState.page == .library, supportsDirectAppInspection,
           !appsState.showsDiskScan, !isSectionDataReady(.apps) {
            // Start on selection so the outgoing workspace and the library can share the read.
            beginPageLoad(.apps, folder: "", request: pages.request, force: false)
            return
        }
        guard destination == .explore, canUseSavedLocation, let client, let query = directoryQuery(mode: browseMode) else { return }
        exploreState.beginDirectoryEntryRead(client: client, query: query)
    }

    var browseParentPath: String? {
        guard let root = status?.last?.root else { return nil }
        return FolderBreadcrumb.parent(path: browsePath, root: root)
    }

    var cancellableBrowseOpening: UUID? {
        guard section == .explore, pages.activeSection == .explore, let destination = pendingFolderPath,
              !FilePathKey.matches(destination, browsePath), browseChartSlice?.root != nil, !browseChartIsStale else { return nil }
        return pages.request
    }

    func cancelBrowseOpening(_ request: UUID) {
        guard cancellableBrowseOpening == request else { return }
        cancelPageLoad()
        pendingFolderPath = nil
    }

    func stayInBrowseFileFolder(_ folder: String, cancelling destination: String, request: UUID) -> Bool {
        guard section == .explore, expandedChart == nil, !folder.isEmpty, !FilePathKey.matches(folder, destination),
              pages.request == request, FilePathKey.matches(browseTargetPath, destination) else { return false }
        let previousMap = FilePathKey.matches(slice?.path, folder) ? slice : pages.folders[.init(path: folder)]
        cancelPageLoad()
        pendingFolderPath = nil
        exploreState.folderFailure = nil
        path = folder
        // The destination chart may already have displaced the previous map.
        if !FilePathKey.matches(slice?.path, folder) { slice = previousMap }
        return true
    }

    func canUseBrowseChart(at path: String, revision: Int) -> Bool {
        section == .explore && FilePathKey.matches(browsePath, path) && resultsRevision == revision && !browseChartIsStale
    }

    var browseChartSlice: DiskSlice? {
        if let slice, slice.root != nil { return slice }
        return readyStorageMap(at: browsePath)
    }

    private func readyStorageMap(at folder: String) -> DiskSlice? {
        guard overviewPhase(.map) == .ready, let overviewSlice, overviewSlice.root != nil,
              FilePathKey.matches(overviewSlice.path, status?.last?.root), FilePathKey.matches(overviewSlice.path, folder) else { return nil }
        return overviewSlice
    }

    var browseChartRevision: Int { slice?.root == nil ? resultsRevision : browseSliceRevision }
    var browseChartIsStale: Bool { browseChartRevision != resultsRevision }

    func updateBrowseHover() {
        // Link the visible map and its Contents, including the shared Storage root.
        let map = section == .explore && client != nil && !browseChartIsStale ? browseChartSlice : nil
        if let reveal = exploreState.contentsReveal, !FilePathKey.matches(map?.path, reveal.path) || browseChartRevision != reveal.revision {
            exploreState.contentsReveal = nil
        }
        exploreState.mapHover.configure(map)
    }

    func cachedBrowseRoot(at path: String) -> DiskNode? {
        pages.folders[.init(path: path)]?.root ?? readyStorageMap(at: path)?.root
    }

    func presentBrowseFolder(_ folder: String, from client: EbbClient, scanID: String) {
        guard !Task.isCancelled, section == .explore, expandedChart == nil, self.client === client,
              status?.last?.id == scanID, FilePathKey.matches(browseTargetPath, folder), !FilePathKey.matches(folder, path) else { return }
        // The verified file result can define the folder before its map is ready.
        if !FilePathKey.matches(slice?.path, folder) { slice = nil }
        path = folder
    }

    func isSectionDataReady(_ target: SidebarSection) -> Bool {
        guard client != nil else { return true }
        if pages.loadedSections.contains(target) { return true }
        switch target {
        case .overview:
            return status?.last == nil || isOverviewReadyToPresent
        case .explore, .background, .maintenance, .systemActivity, .homebrew:
            return true
        case .findings:
            return status?.last == nil || !findings.isEmpty || !findingsState.all.isEmpty || overviewPhase(.findings) != .pending
        case .apps:
            return appsState.page != .library || !appsState.listing.entries.isEmpty || appsState.catalogue != nil || (!supportsDirectAppInspection && status?.last == nil)
        case .duplicates:
            return duplicates != nil
        case .sources:
            return status?.last == nil || (!sourcePhase.isLoading && !packagePhase.isLoading && (sources != nil || sourcePhase.error != nil || packages != nil || packagePhase.error != nil))
        case .history:
            return !history.isEmpty
        case .activity:
            return !operationHistory.operations.isEmpty || operationHistory.phase.isFailure
        case .settings:
            return settings != nil
        }
    }

    func updateDisplayedSection() {
        sectionHoldTask?.cancel()
        sectionHoldTask = nil
        if isSectionDataReady(section) {
            setDisplayedSection(section)
            return
        }
        let target = section
        let delay = sectionHoldNanoseconds
        sectionHoldTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: delay) }
            catch { return }
            guard let self, !Task.isCancelled, self.section == target else { return }
            self.setDisplayedSection(target)
        }
    }

    func revealDisplayedSectionIfReady() {
        guard displayedSection != section, isSectionDataReady(section) else { return }
        sectionHoldTask?.cancel()
        sectionHoldTask = nil
        setDisplayedSection(section)
    }

    private func revealDisplayedSection(for target: SidebarSection) {
        guard section == target, displayedSection != target else { return }
        sectionHoldTask?.cancel()
        sectionHoldTask = nil
        setDisplayedSection(target)
    }

    func load(force: Bool = false) async {
        guard !Task.isCancelled else { return }
        if section == .apps && appsState.page != .library {
            cancelPageLoad()
            revealDisplayedSectionIfReady()
            return
        }
        if !force && section != .explore && pages.activeSection == section, let existing = pages.task {
            await existing.value
            revealDisplayedSectionIfReady()
            return
        }
        let requested = section
        if !force && requested != .explore && pages.loadedSections.contains(requested) &&
            (requested != .findings || canAnnotateCleanupFindings) {
            if pages.task != nil { cancelPageLoad() }
            revealDisplayedSectionIfReady()
            return
        }
        cancelPageLoad()
        let request = pages.request
        if requested == .overview, status?.last == nil {
            revealDisplayedSectionIfReady()
            return
        }
        let fallbackFolder = path.isEmpty ? status?.last?.root ?? "" : path
        let failedFolder = requested == .explore ? exploreState.folderFailure?.path : nil
        let folder = pendingFolderPath ?? failedFolder ?? fallbackFolder
        if failedFolder != nil {
            pendingFolderPath = folder
            exploreState.folderFailure = nil
        }
        if requested == .explore, !force, !FilePathKey.matches(folder, failedFolder),
           let cached = pages.folders[.init(path: folder)] ?? readyStorageMap(at: folder) {
            if !FilePathKey.matches(slice?.path, cached.path) || slice != cached || browseChartIsStale { slice = cached }
            if !FilePathKey.matches(path, cached.path) { path = cached.path }
            if pendingFolderPath != nil { pendingFolderPath = nil }
            revealDisplayedSectionIfReady()
            return
        }
        if requested == .explore && force { exploreState.invalidateDirectory() }
        let task = beginPageLoad(requested, folder: folder, request: request, force: force)
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    @discardableResult
    private func beginPageLoad(_ requested: SidebarSection, folder: String, request: UUID, force: Bool) -> Task<Void, Never> {
        loading = true
        pages.activeSection = requested
        let task = Task {
            guard pages.request == request else { return }
            if !Task.isCancelled {
                await fetchPage(requested, path: folder, request: request, force: force)
            }
            guard pages.request == request else { return }
            loading = false
            pages.task = nil
            pages.activeSection = nil
            if pendingFolderPath != nil { pendingFolderPath = nil }
            revealDisplayedSectionIfReady()
        }
        pages.task = task
        return task
    }

    private func fetchPage(_ requested: SidebarSection, path requestedPath: String, request: UUID, force: Bool) async {
        guard let client else { return }
        let includeIgnoredFindings = requested == .findings && findingsState.showIgnored
        do {
            switch requested {
            case .overview:
                if force { retryOverviewComparison() }
                // A forced refresh with a partial failure must also retire the older cache entry.
                pages.loadedSections.remove(.overview)
                guard await loadOverview(client: client, request: request, force: force) else { return }
            case .explore:
                guard status?.last != nil else { return }
                let tree = try await WorkspaceMapRead.read(requestedPath, from: client)
                try Task.checkCancellation()
                if pages.request == request && section == requested && self.client === client {
                    cacheFolder(tree)
                    path = tree.path
                    // Retire opening feedback in the same display update as the
                    // verified map, without waiting for the parent task to resume.
                    if FilePathKey.matches(pendingFolderPath, tree.path) { pendingFolderPath = nil }
                    slice = tree
                }
            case .findings:
                guard status?.last != nil else { return }
                let response: FindingsResponse = try await client.get(includeIgnoredFindings ? "/findings?ignored=1" : "/findings")
                try Task.checkCancellation()
                guard pages.request == request, self.client === client, findingsState.showIgnored == includeIgnoredFindings else { return }
                acceptCleanupFindings(response, includesIgnored: includeIgnoredFindings)
            case .apps:
                if supportsDirectAppInspection && !appsState.showsDiskScan {
                    let paths = appsState.chosenPaths
                    let catalogue = try await client.applicationCatalogue(paths: paths)
                    try Task.checkCancellation()
                    guard pages.request == request, self.client === client, section == .apps,
                          appsState.page == .library, !appsState.showsDiskScan,
                          paths.elementsEqual(appsState.chosenPaths, by: FilePathKey.matches) else { return }
                    let entering = appsState.catalogue == nil && displayedSection != .apps && appsState.pendingURL == nil
                    acceptLiveAppCatalogue(catalogue)
                    supportsAppRemovalSelection = true
                    resolvePendingApplication()
                    if entering, let app = selectedAppForInspection { inspectApplication(app) }
                    break
                }
                guard status?.last != nil else { resolvePendingApplication(); return }
                let response: AppsResponse = try await client.get("/apps")
                try Task.checkCancellation()
                guard pages.request == request, self.client === client else { return }
                apps = response.apps
                supportsAppRemovalSelection = engineCapabilities.contains("selective-app-removal-v1")
                resolvePendingApplication()
            case .duplicates:
                let value: DuplicatesState = try await client.get("/duplicates")
                try Task.checkCancellation()
                guard pages.request == request else { return }
                duplicates = value
                supportsVerifiedDuplicateRemoval = engineCapabilities.contains("verified-duplicate-removal-v1")
            case .sources:
                guard status?.last != nil else { return }
                guard await loadInsights(client: client, request: request) else { return }
            case .history:
                let response: HistoryResponse = try await client.get("/history")
                try Task.checkCancellation()
                guard pages.request == request else { return }
                history = response.snapshots
            case .activity:
                await operationHistory.load(client: client, paged: engineCapabilities.contains("operation-pages-v1"))
            case .settings:
                settingsReadRequest = request
                let value: EbbCore.Settings = try await client.get("/settings")
                try Task.checkCancellation()
                guard pages.request == request, settingsReadRequest == request else { return }
                settings = value
                preferencesState.accept(value)
            case .background, .maintenance, .systemActivity, .homebrew: break // Local native tools own their state.
            }
            if pages.request == request {
                pages.loadedSections.insert(requested)
                revealDisplayedSectionIfReady()
            }
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled, pages.request == request, section == requested, self.client === client,
                  requested != .settings || settingsReadRequest == request else { return }
            if requested == .explore {
                exploreState.folderFailure = ExplorerFolderFailure(path: requestedPath, message: error.localizedDescription)
            } else if requested == .findings {
                guard findingsState.showIgnored == includeIgnoredFindings else { return }
                findingsState.read.error = error.localizedDescription
                pages.loadedSections.remove(.findings)
            } else {
                self.error = error.localizedDescription
            }
            revealDisplayedSection(for: requested)
        }
    }

    func cancelPageLoad() {
        operationHistory.cancel()
        pages.task?.cancel()
        pages.task = nil
        pages.activeSection = nil
        pages.request = UUID()
        if loading { loading = false }
        if sourcePhase.isLoading { sourcePhase = .unloaded }
        if packagePhase.isLoading { packagePhase = .unloaded }
    }

    func invalidateResults() {
        // Live events can invalidate the page before the new status arrives.
        // Freeze the last presented reading before its read phases are reset.
        if section == .overview, displayedSection == .overview, client != nil, let snapshot = status?.last,
           previousDashboard == nil || isOverviewInitialReady {
            previousDashboard = StorageDashboardReading(store: self, snapshot: snapshot)
        }
        cancelPageLoad()
        exploreState.invalidateLargeFiles()
        exploreState.invalidateDirectory()
        exploreState.folderFailure = nil
        historyState.clearComparison()
        resultsRevision += 1
        findingsState.read.error = nil
        pages.loadedSections.removeAll()
        overviewReads.removeAll()
        exploreState.mapHover.configure(nil)
        pages.folders.removeAll()
        pages.folderOrder.removeAll()
    }

    private func cacheFolder(_ tree: DiskSlice) {
        let path = FilePathKey(path: tree.path)
        pages.folders[path] = tree
        pages.folderOrder.removeAll { $0 == path }
        pages.folderOrder.append(path)
        if pages.folderOrder.count > 12 { pages.folders.removeValue(forKey: pages.folderOrder.removeFirst()) }
    }
}
