import EbbCore

extension EbbStore {
    func accept(_ newStatus: Status) {
        if newStatus.scan.running || status?.last != newStatus.last { liveScan.notice = nil }
        if status?.last != newStatus.last { liveScan.stopped = false; liveScan.stopRequested = false }
        if newStatus.scan.running && !liveScan.stopRequested { liveScan.stopped = false }
        if !newStatus.scan.running && liveScan.stopRequested { liveScan.stopped = true; liveScan.stopRequested = false }
        if newStatus.scan.error == "context canceled" { liveScan.stopped = true }
        if status?.last != newStatus.last { invalidateResults(); capacityState.invalidate() }
        if status?.last?.id != newStatus.last?.id { latestDiff = nil }
        if !newStatus.scan.running { progress = nil }
        if let message = newStatus.scan.error, !message.isEmpty, message != "context canceled", message != status?.scan.error { error = message }
        if status?.last?.root != newStatus.last?.root {
            expandedChart = nil
            path = ""
            pendingFolderPath = nil
            children = []
            slice = nil
            volume = nil
            sources = nil
            packages = nil
            sourcePhase = .unloaded; packagePhase = .unloaded
            packageBrowser.reset()
            overviewSlice = nil
            ages = nil
            findings = []
            findingsState.all = []
            findingsState.expandedGroups.removeAll()
            findingsState.inspectedKey = nil
            findingsState.showsLocations = false
            findingCategory = nil
            reclaimable = 0
            presets = []
            apps = []
            if !supportsDirectAppInspection { appsState.selectedPath = nil; supportsAppRemovalSelection = false }
            selectedFindings.removeAll()
            selectedPaths.removeAll()
            exploreState.reset()
        }
        if status != newStatus { status = newStatus }
        else { observationReadiness.setBusy(.scan, newStatus.scan.running) }
    }
}
