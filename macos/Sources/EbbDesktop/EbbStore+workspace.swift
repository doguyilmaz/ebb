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
        UserDefaults.standard.set(ExplorerMode.files.rawValue, forKey: "explore.mode")
        UserDefaults.standard.set(0, forKey: "explore.fileAge")
        exploreState.filter = ""
        Task { await openFolder(status?.last?.root ?? path) }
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
        defaults.set(ExplorerMode.list.rawValue, forKey: "explore.mode")
        if exploreState.filter != filter { exploreState.filter = filter }
        expandedChart = nil
        exploreState.mapFocusRequest = nil
        if canUseBrowseChart(at: path, revision: resultsRevision), browseChartSlice?.path == path,
           pendingFolderPath == nil, exploreState.folderFailure == nil { return }
        await openFolder(path)
    }

    func showSavedFolderMap(_ path: String) async {
        UserDefaults.standard.set(ExplorerMode.sunburst.rawValue, forKey: "explore.mode")
        await openFolder(path)
    }
}
