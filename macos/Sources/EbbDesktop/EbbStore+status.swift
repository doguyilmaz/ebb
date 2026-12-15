import EbbCore

extension EbbStore {
    func accept(_ newStatus: Status, reportRepeatedScanFailure: Bool = false, afterCompletion: Bool = false) {
        markStatusAvailable()
        let scanChanged = status?.last?.id != newStatus.last?.id
        let snapshotChanged = status?.last != newStatus.last
        let rootChanged = status?.last?.root != newStatus.last?.root
        let unmount = savedUnmount(in: newStatus)
        if (newStatus.scan.running || snapshotChanged || newStatus.scan.stopped == true), liveScan.notice != nil { liveScan.notice = nil }
        if snapshotChanged {
            resetSavedLocationCheck(keeping: unmount)
            liveScan.stopped = false
            liveScan.stopRequested = false
            if newStatus.last != nil { liveScan.firstScanLocation = nil }
        }
        let scan = newStatus.scan
        let legacyStop = scan.error == "context canceled" || (scan.stopped == nil && scan.error == nil && (liveScan.stopRequested || liveScan.stopped))
        let stopped = !scan.running && (scan.stopped == true || legacyStop)
        if liveScan.stopped != stopped { liveScan.stopped = stopped }
        if !scan.running { liveScan.stopRequested = false }
        if snapshotChanged { invalidateResults(); capacityState.invalidate() }
        if newStatus.last == nil { previousDashboard = nil }
        if scanChanged { latestDiff = nil }
        if scanChanged || rootChanged {
            findingsState.showsSelection = false
            selectedFindings.removeAll()
            selectedPaths.removeAll()
            exploreState.detailTarget = nil
        }
        if !scan.running {
            if progress != nil { progress = nil }
        } else {
            // A reconnect can miss the first events. A delayed status for
            // the same scan must not rewind a more recent live count.
            let switchedRoot = status?.scan.running == true && status?.scan.root != scan.root
            if (afterCompletion || progress == nil || switchedRoot || updatesWarning != nil) && progress != scan.progress {
                progress = scan.progress
            }
        }
        let earlier = status?.scan
        var failedLocation: String?
        var locationFailure: ScanLocationFailure?
        if !scan.running, let message = scan.error, !message.isEmpty, message != "context canceled",
           reportRepeatedScanFailure || scan.error != earlier?.error || scan.errorCode != earlier?.errorCode || scan.root != earlier?.root {
            let failure = ScanLocationFailure(code: scan.errorCode)
            if failure != nil || scan.errorCode == "scan-location-changed" || scan.errorCode == "scan-location-unavailable" {
                liveScan.notice = .locationUnavailable(scan.root, failure: failure)
                failedLocation = scan.root
                locationFailure = failure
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
        if snapshotChanged, let unmount, let client {
            checkSavedLocation(on: client, recovering: unmount)
        } else if let saved = newStatus.last, saved.root == failedLocation, let client,
                  engineCapabilities.contains("bound-scan-root-v1"), markSavedLocationUnavailable(saved, failure: locationFailure),
                  let issue = currentSavedLocationIssue {
            // Scan status names a path, not the particular selection that failed.
            checkSavedLocation(on: client, recovering: issue)
        }
    }
}
