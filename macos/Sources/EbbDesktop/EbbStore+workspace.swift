import AppKit

extension EbbStore {
    func activateWorkspace() {
        if let window = workspaceWindow {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { [weak self] _, error in
                if let message = error?.localizedDescription {
                    DispatchQueue.main.async { self?.error = message }
                }
            }
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func showLargeFiles() {
        let source = client, visit = workspaceVisit
        Task {
            guard source === client, workspaceVisit == visit else { return }
            await openLargeFiles(sortedBy: "size")
        }
    }

    func showCleanup(category: String? = nil) {
        findingsState.showsSelection = false
        findingCategory = category
        findingsState.safety = "all"
        findingsState.filter = ""
        findingsState.outcome = nil
        findingsState.showIgnored = false
        findingsState.inspectorPage = .overview
        findingsState.inspect(category.map { "category:" + $0 })
        section = .findings
    }

    func showDuplicates(_ mode: DuplicateMode) {
        if duplicateMode != mode { duplicateMode = mode }
        section = .duplicates
    }

    func showFolderContents(_ path: String, matching filter: String = "", defaults: UserDefaults = .standard) async {
        let folder = status?.last.flatMap { FolderBreadcrumb.recordedPath(path, root: $0.root) } ?? path
        // The map action explicitly submits its filter, even when returning to the same folder.
        exploreState.requestedDirectory = nil
        exploreState.setFileFilter(filter, at: folder)
        defaults.set(ExplorerMode.list.rawValue, forKey: "explore.mode")
        expandedChart = nil
        exploreState.mapFocusRequest = nil
        if canUseBrowseChart(at: folder, revision: resultsRevision), FilePathKey.matches(browseChartSlice?.path, folder),
           pendingFolderPath == nil, exploreState.folderFailure == nil { return }
        await openFolder(folder)
    }

    func showNewestLargeFiles(defaults: UserDefaults = .standard) async {
        await openLargeFiles(sortedBy: "modified", defaults: defaults)
    }

    func openLargeFiles(sortedBy column: String, defaults: UserDefaults = .standard) async {
        guard let root = status?.last?.root, !Task.isCancelled else { return }
        exploreState.largeFileKind = .all
        exploreState.tableSortColumn = column
        exploreState.tableSortAscending = false
        exploreState.requestedDirectory = nil
        exploreState.setFileFilter("", at: root)
        defaults.set(ExplorerMode.files.rawValue, forKey: "explore.mode")
        defaults.set(0, forKey: "explore.fileAge")
        expandedChart = nil
        exploreState.mapFocusRequest = nil
        await openFolder(root)
    }

    func showSavedFolderMap(_ path: String) async {
        UserDefaults.standard.set(ExplorerMode.sunburst.rawValue, forKey: "explore.mode")
        await openFolder(path)
    }
}
