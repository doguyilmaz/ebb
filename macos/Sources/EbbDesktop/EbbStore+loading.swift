import EbbCore
import Foundation

extension EbbStore {
    var browsePath: String {
        if let slice, slice.root != nil { return slice.path }
        if !path.isEmpty { return path }
        return pendingFolderPath ?? exploreState.folderFailure?.path ?? status?.last?.root ?? ""
    }

    var browseTargetPath: String {
        pendingFolderPath ?? exploreState.folderFailure?.path ?? browsePath
    }

    var browseChartSlice: DiskSlice? {
        if let slice, slice.root != nil { return slice }
        // The Storage map is a shallower view of the same saved scan.
        // Keep it out of the folder cache so Browse still requests its detail.
        guard overviewPhase(.map) == .ready, let overviewSlice, overviewSlice.root != nil,
              overviewSlice.path == status?.last?.root, overviewSlice.path == browsePath else { return nil }
        return overviewSlice
    }

    var browseChartIsStale: Bool {
        slice?.root != nil && browseSliceRevision != resultsRevision
    }

    func presentBrowseFolder(_ folder: String, from client: EbbClient, scanID: String) {
        guard !Task.isCancelled, section == .explore, expandedChart == nil, self.client === client,
              status?.last?.id == scanID, browseTargetPath == folder, folder != path else { return }
        // The verified file result can define the folder before its map is ready.
        if slice?.path != folder { slice = nil }
        path = folder
    }

    func isSectionDataReady(_ target: SidebarSection) -> Bool {
        guard client != nil else { return true }
        if pages.loadedSections.contains(target) { return true }
        switch target {
        case .overview:
            return status?.last == nil || [OverviewReadPart.capacity, .findings, .ages, .map].allSatisfy { overviewPhase($0) != .pending }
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
        cancelPageLoad()
        let request = pages.request
        let requested = section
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
        if requested == .explore, !force, folder != failedFolder, let cached = pages.folders[folder] {
            slice = cached
            path = cached.path
            pendingFolderPath = nil
            loading = false
            revealDisplayedSectionIfReady()
            return
        }
        if !force && requested != .explore && pages.loadedSections.contains(requested) {
            loading = false
            revealDisplayedSectionIfReady()
            return
        }
        if requested == .explore && force { exploreState.invalidateDirectory() }
        loading = true
        pages.activeSection = requested
        let task = Task { await fetchPage(requested, path: folder, request: request, force: force) }
        pages.task = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        if pages.request == request {
            loading = false
            pages.task = nil
            pages.activeSection = nil
            pendingFolderPath = nil
            revealDisplayedSectionIfReady()
        }
    }

    private func fetchPage(_ requested: SidebarSection, path requestedPath: String, request: UUID, force: Bool) async {
        guard let client else { return }
        do {
            switch requested {
            case .overview:
                // A forced refresh with a partial failure must also retire the older cache entry.
                pages.loadedSections.remove(.overview)
                guard await loadOverview(client: client, request: request, force: force) else { return }
            case .explore:
                guard status?.last != nil else { return }
                let chartQuery = DiskFormat.query("/tree", ["path": requestedPath, "depth": "4", "maxNodes": "250", "minShare": "0"])
                let tree: DiskSlice = try await client.get(chartQuery)
                try Task.checkCancellation()
                guard tree.root != nil else { throw EbbClientError.invalidResponse }
                if pages.request == request && section == requested && self.client === client {
                    cacheFolder(tree)
                    path = tree.path
                    slice = tree
                }
            case .findings:
                guard status?.last != nil else { return }
                let response: FindingsResponse = try await client.get(findingsState.showIgnored ? "/findings?ignored=1" : "/findings")
                try Task.checkCancellation()
                guard pages.request == request else { return }
                findingsState.all = response.findings
                findings = response.findings.filter { !$0.ignored }
                reclaimable = response.reclaimable
                selectedFindings.formIntersection(Set(findings.map(\.id)))
            case .apps:
                if supportsDirectAppInspection && !appsState.showsDiskScan {
                    let catalogue = try await client.applicationCatalogue(paths: appsState.chosenPaths)
                    try Task.checkCancellation()
                    guard pages.request == request, self.client === client else { return }
                    appsState.replaceCatalogue(catalogue)
                    supportsAppRemovalSelection = true
                    resolvePendingApplication()
                    break
                }
                guard status?.last != nil else { resolvePendingApplication(); return }
                let response: AppsResponse = try await client.get("/apps")
                try Task.checkCancellation()
                guard pages.request == request else { return }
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
        loading = false
        if sourcePhase.isLoading { sourcePhase = .unloaded }
        if packagePhase.isLoading { packagePhase = .unloaded }
    }

    func invalidateResults() {
        cancelPageLoad()
        exploreState.invalidateLargeFiles()
        exploreState.invalidateDirectory()
        exploreState.folderFailure = nil
        resultsRevision += 1
        pages.loadedSections.removeAll()
        overviewReads.removeAll()
        pages.folders.removeAll()
        pages.folderOrder.removeAll()
    }

    private func cacheFolder(_ tree: DiskSlice) {
        let path = tree.path
        pages.folders[path] = tree
        pages.folderOrder.removeAll { $0 == path }
        pages.folderOrder.append(path)
        if pages.folderOrder.count > 12 { pages.folders.removeValue(forKey: pages.folderOrder.removeFirst()) }
    }
}
