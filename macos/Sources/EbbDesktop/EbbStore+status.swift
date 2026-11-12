import EbbCore

extension EbbStore {
    func accept(_ newStatus: Status) {
        if status?.last != newStatus.last { invalidateResults() }
        if status?.last?.id != newStatus.last?.id { latestDiff = nil }
        if !newStatus.scan.running { progress = nil }
        if let message = newStatus.scan.error, !message.isEmpty, message != status?.scan.error { error = message }
        if status?.last?.root != newStatus.last?.root {
            expandedChart = nil
            path = ""
            pendingFolderPath = nil
            children = []
            slice = nil
            volume = nil
            sources = nil
            packages = nil
            overviewSlice = nil
            ages = nil
            findings = []
            findingsState.all = []
            findingsState.expanded.removeAll()
            findingCategory = nil
            reclaimable = 0
            presets = []
            apps = []
            supportsAppRemovalSelection = false
            selectedFindings.removeAll()
            selectedPaths.removeAll()
            exploreState.reset()
        }
        if status != newStatus { status = newStatus }
    }
}
