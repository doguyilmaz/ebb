import EbbCore
import Foundation

extension EbbStore {
    func load(force: Bool = false) async {
        guard !Task.isCancelled else { return }
        if section == .apps && appsState.page != .library { cancelPageLoad(); return }
        cancelPageLoad()
        let request = pages.request
        let requested = section
        let folder = pendingFolderPath ?? (path.isEmpty ? (status?.last?.root ?? "") : path)
        if requested == .explore, !force, let cached = pages.folders[folder],
           engineCapabilities.contains("directory-list-v1") || cached.hasLegacyChildren {
            children = cached.children
            slice = cached.slice
            path = folder
            pendingFolderPath = nil
            loading = false
            return
        }
        if !force && requested != .explore && pages.loadedSections.contains(requested) {
            loading = false
            return
        }
        loading = true
        let task = Task { await fetchPage(requested, path: folder, request: request) }
        pages.task = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        if pages.request == request { loading = false; pages.task = nil; pendingFolderPath = nil }
    }

    private func fetchPage(_ requested: SidebarSection, path requestedPath: String, request: UUID) async {
        guard let client else { return }
        do {
            switch requested {
            case .overview:
                guard status?.last != nil else { return }
                async let disk: StorageBreakdown = client.get("/volume")
                async let found: FindingsResponse = client.get("/findings")
                async let age: AgeDistribution = client.get("/ages")
                async let quick: [CleanupPreset] = client.get("/presets")
                async let changes: DiffResponse? = try? client.get("/history/diff")
                async let map: DiskSlice = client.get("/tree?depth=3&maxNodes=100&minShare=0")
                let values = try await (disk, found, age, quick, map)
                try Task.checkCancellation()
                guard pages.request == request else { return }
                volume = values.0
                findings = values.1.findings
                reclaimable = values.1.reclaimable
                ages = values.2
                presets = values.3
                overviewSlice = values.4
                // History is optional and can read older snapshots from disk.
                // Publish the usable dashboard before waiting for that work.
                let comparison = await changes
                try Task.checkCancellation()
                guard pages.request == request else { return }
                latestDiff = comparison
            case .explore:
                guard status?.last != nil else { return }
                let chartQuery = DiskFormat.query("/tree", ["path": requestedPath, "depth": "4", "maxNodes": "250", "minShare": "0"])
                let snapshot: FolderSnapshot
                if engineCapabilities.contains("directory-list-v1") {
                    // File browsing owns its separate /directory request. The
                    // chart and its side list both use this bounded tree.
                    let tree: DiskSlice = try await client.get(chartQuery)
                    snapshot = FolderSnapshot(children: [], slice: tree, hasLegacyChildren: false)
                } else {
                    let query = DiskFormat.query("/children", ["path": requestedPath, "limit": "2000"])
                    async let items: ChildrenResponse = client.get(query)
                    async let chart: DiskSlice = client.get(chartQuery)
                    let (response, tree) = try await (items, chart)
                    guard response.path == tree.path else { throw EbbClientError.invalidResponse }
                    snapshot = FolderSnapshot(children: response.items, slice: tree)
                }
                try Task.checkCancellation()
                if pages.request == request && section == requested && self.client === client {
                    cacheFolder(snapshot)
                    path = snapshot.slice.path
                    children = snapshot.children
                    slice = snapshot.slice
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
            if pages.request == request { pages.loadedSections.insert(requested) }
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled, pages.request == request, section == requested,
               requested != .settings || settingsReadRequest == request { self.error = error.localizedDescription }
        }
    }

    func cancelPageLoad() {
        operationHistory.cancel()
        pages.task?.cancel()
        pages.task = nil
        pages.request = UUID()
        loading = false
        if sourcePhase.isLoading { sourcePhase = .unloaded }
        if packagePhase.isLoading { packagePhase = .unloaded }
    }

    func invalidateResults() {
        cancelPageLoad()
        resultsRevision += 1
        pages.loadedSections.removeAll()
        pages.folders.removeAll()
        pages.folderOrder.removeAll()
    }

    private func cacheFolder(_ snapshot: FolderSnapshot) {
        let path = snapshot.slice.path
        pages.folders[path] = snapshot
        pages.folderOrder.removeAll { $0 == path }
        pages.folderOrder.append(path)
        if pages.folderOrder.count > 12 { pages.folders.removeValue(forKey: pages.folderOrder.removeFirst()) }
    }
}
