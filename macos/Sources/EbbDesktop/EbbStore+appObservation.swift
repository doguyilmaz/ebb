import EbbCore
import EbbRuntime

extension EbbStore {
    var canEnableApplicationObservation: Bool { supportsAppObservation && client != nil }
    var applicationObservationMayRead: Bool {
        client != nil && !working && !loading && reviewPlan == nil && !appsState.choosingApplication &&
            !maintenanceState.preparingFolder && !maintenanceState.choosingFolder &&
            brewState.review == nil && backgroundItemsState.review == nil && maintenanceState.proposedFolder == nil
    }
    func setApplicationObservation(_ value: Bool) {
        guard watchesRemovedApps != value else { return }
        watchesRemovedApps = value
        if value { retryApplicationObservation() } else { removedApps.cancel() }
    }
    func startApplicationObservationIfNeeded() {
        // Published activity values reach this gate before their stored values
        // change. The worker rechecks actual state after admission/drain.
        guard watchesRemovedApps, supportsAppObservation, observationReadiness.isEligible,
              removedApps.phase == .off, let client else { return }
        removedApps.start(client: client, paths: appsState.chosenPaths)
    }
    func retryApplicationObservation() {
        guard watchesRemovedApps, supportsAppObservation, applicationObservationMayRead, let client else { return }
        removedApps.start(client: client, paths: appsState.chosenPaths)
    }

    func earlierApplication(for item: BackgroundItem) -> RemovedAppEntry? {
        guard supportsAppObservation, watchesRemovedApps,
              let path = RemovedAppHelper.applicationPath(for: item) else { return nil }
        return removedApps.earlierApp(at: path)
    }

    func showEarlierApplication(for item: BackgroundItem, candidateID: String, sessionID: String) {
        guard section == .background, applicationObservationMayRead, !backgroundItemsState.loading,
              backgroundItemsState.error == nil, backgroundItemsState.selected == item,
              let entry = earlierApplication(for: item), entry.id == candidateID,
              removedApps.show(RemovedAppHelper(sessionID: sessionID, candidateID: entry.id,
                                               applicationPath: entry.application.path, item: item)) else { return }
        showAppsPage(.leftovers)
    }
    func inspectRemovedApplication(_ entry: RemovedAppEntry, force: Bool = false) {
        guard supportsAppObservation, let client, let session = removedApps.session,
              removedApps.phase == .watching, entry.canCheck,
              !scanRunning, !duplicateRunning, !cleaning, busyAction == nil,
              !maintenanceState.isRunning, !brewState.isRunning, !backgroundItemsState.isRunning else { return }
        let selection = ApplicationPresenceSelection(session: session.id, candidate: entry.id)
        if !force, appInspection.presenceSelection == selection, appInspection.isBusy || appInspection.phase.ready != nil { return }
        appInspection.inspect(entry.application, presence: selection, client: client) { [weak observation = removedApps] in
            guard let observation else { throw CancellationError() }
            try await observation.waitForCurrentRead()
        }
    }
    func dismissRemovedApplication(_ entry: RemovedAppEntry) async {
        guard applicationObservationMayRead else { return }
        if appInspection.presenceSelection?.candidate == entry.id { await appInspection.stop() }
        await removedApps.dismiss(entry.id).value
    }
    func reconcileRemovedApplicationInspection(_ value: ApplicationPresenceSession?) {
        guard let selection = appInspection.presenceSelection else { return }
        guard let value, value.id == selection.session, value.state == "watching",
              value.candidates.contains(where: { $0.id == selection.candidate && $0.state == "missing" && ($0.expiryDate ?? .distantPast) > .now }) else {
            let retained = value ?? removedApps.session
            if let retained, retained.id == selection.session, retained.candidates.contains(where: { $0.id == selection.candidate }), let ready = appInspection.phase.ready {
                // Keep the earlier rows visible without removal authority when
                // locations become uncertain; a fresh check is still required.
                appInspection.needsRecheck(id: ready.id)
            } else { appInspection.cancel() }
            return
        }
    }
}
