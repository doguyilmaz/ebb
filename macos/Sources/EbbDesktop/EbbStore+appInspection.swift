import EbbCore
import Foundation

extension EbbStore {
    var canInspectApplication: Bool {
        supportsDirectAppInspection && client != nil && !scanRunning && !duplicateRunning && !cleaning &&
        busyAction == nil && reviewPlan == nil && !maintenanceState.isRunning && !brewState.isRunning && !backgroundItemsState.isRunning
    }

    func inspectApplication(_ app: ApplicationMetadata, force: Bool = false) {
        guard canInspectApplication, let client else { return }
        if !force, appInspection.phase.path == app.path,
           appInspection.phase.isBusy || appInspection.phase.ready != nil { return }
        appInspection.inspect(app, client: client, paths: appsState.chosenPaths)
    }

    func ownsAppReview(_ request: PlanRequest, entry: ApplicationLibraryEntry?) -> Bool {
        if let entry {
            guard request.app == entry.path, section == .apps, appsState.page == .library,
                  appsState.selectedPath == entry.path, appsState.entry(at: entry.path) == entry else { return false }
        }
        if let id = request.appInspection {
            guard let ready = appInspection.phase.ready, ready.id == id, ready.report.application.path == request.app else { return false }
        }
        return true
    }

    func refreshAppLibrary() async {
        await appInspection.stop()
        guard section == .apps, appsState.page == .library, !Task.isCancelled else { return }
        await load(force: true)
        if let selected = appsState.listing.entry(at: appsState.selectedPath), case .live(let app) = selected { inspectApplication(app) }
    }

    func showScannedAppInventory() async {
        guard let client, status?.last != nil, !working else { return }
        let request = UUID(); appsState.sourceRequest = request
        cancelPageLoad()
        await appInspection.stop()
        do {
            let response: AppsResponse = try await client.get("/apps")
            guard self.client === client, section == .apps, appsState.page == .library, appsState.sourceRequest == request, !Task.isCancelled else { return }
            appsState.showsDiskScan = true
            apps = response.apps
            supportsAppRemovalSelection = engineCapabilities.contains("selective-app-removal-v1")
        } catch { if self.client === client, appsState.sourceRequest == request, !Task.isCancelled { self.error = error.localizedDescription } }
    }

    func showLiveAppLibrary() {
        appsState.sourceRequest = UUID()
        appsState.showsDiskScan = false
        if appsState.catalogue == nil { Task { await load(force: true) }; return }
        if let selected = appsState.listing.entry(at: appsState.selectedPath), case .live(let app) = selected { inspectApplication(app) }
    }
}
