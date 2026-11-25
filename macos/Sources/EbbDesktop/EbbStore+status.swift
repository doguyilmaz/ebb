import EbbCore

extension EbbStore {
    func accept(_ newStatus: Status, reportRepeatedScanFailure: Bool = false) {
        let scanChanged = status?.last?.id != newStatus.last?.id
        let snapshotChanged = status?.last != newStatus.last
        let rootChanged = status?.last?.root != newStatus.last?.root
        let unmount = savedUnmount(in: newStatus)
        if newStatus.scan.running || snapshotChanged { liveScan.notice = nil }
        if snapshotChanged {
            resetSavedLocationCheck(keeping: unmount)
            liveScan.stopped = false
            liveScan.stopRequested = false
            if newStatus.last != nil { liveScan.firstScanLocation = nil }
        }
        if newStatus.scan.running && !liveScan.stopRequested { liveScan.stopped = false }
        if !newStatus.scan.running && liveScan.stopRequested { liveScan.stopped = true; liveScan.stopRequested = false }
        if newStatus.scan.error == "context canceled" { liveScan.stopped = true }
        if snapshotChanged { invalidateResults(); capacityState.invalidate() }
        if scanChanged { latestDiff = nil }
        if scanChanged || rootChanged {
            findingsState.showsSelection = false
            selectedFindings.removeAll()
            selectedPaths.removeAll()
            exploreState.detailTarget = nil
        }
        if !newStatus.scan.running { progress = nil }
        let scan = newStatus.scan
        let earlier = status?.scan
        if !scan.running, let message = scan.error, !message.isEmpty, message != "context canceled",
           reportRepeatedScanFailure || scan.error != earlier?.error || scan.errorCode != earlier?.errorCode || scan.root != earlier?.root {
            if scan.errorCode == "scan-location-changed" {
                liveScan.notice = .locationUnavailable(scan.root)
            } else {
                error = message
            }
        }
        if rootChanged {
            expandedChart = nil
            path = ""
            pendingFolderPath = nil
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
            findingsState.inspectorPage = .overview
            findingCategory = nil
            reclaimable = 0
            presets = []
            apps = []
            if !supportsDirectAppInspection { appsState.selectedPath = nil; supportsAppRemovalSelection = false }
            exploreState.reset()
        }
        if status != newStatus { status = newStatus }
        else { observationReadiness.setBusy(.scan, newStatus.scan.running) }
        if snapshotChanged, unmount != nil, let client {
            checkSavedLocation(on: client, recheckingUnmount: true)
        }
    }
}
