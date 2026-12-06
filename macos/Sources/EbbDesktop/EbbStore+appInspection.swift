import EbbCore
import Foundation

extension EbbStore {
    var canInspectApplication: Bool {
        supportsDirectAppInspection && client != nil && !scanRunning && !duplicateRunning && !cleaning &&
        busyAction == nil && reviewPlan == nil && !maintenanceState.isRunning && !brewState.isRunning && !backgroundItemsState.isRunning
    }

    var libraryInspectionPath: String? {
        guard section == .apps, appsState.page == .library, appsState.usesLiveCatalogue, canInspectApplication else { return nil }
        return appsState.selectedPath
    }

    var selectedAppForInspection: ApplicationMetadata? {
        guard appsState.pendingURL == nil, case .live(let app) = appsState.entry(at: libraryInspectionPath) else { return nil }
        return app
    }

    @discardableResult
    func startInspectionOnAppsPageEntry() -> Bool {
        guard section == .apps else { return false }
        if let app = selectedAppForInspection {
            inspectApplication(app, force: true)
            return true
        }
        guard appsState.page == .leftovers, watchesRemovedApps, let entry = removedApps.selected else { return false }
        return inspectRemovedApplication(entry, force: true)
    }

    func inspectApplication(_ app: ApplicationMetadata, force: Bool = false) {
        guard canInspectApplication, let client else { return }
        if !force, appInspection.presenceSelection == nil, FilePathKey.matches(appInspection.phase.path, app.path),
           !appInspection.phase.allowsAutomaticCheck { return }
        appInspection.inspect(app, client: client, paths: appsState.chosenPaths)
    }

    func ownsAppReview(_ request: PlanRequest, entry: ApplicationLibraryEntry?) -> Bool {
        if let entry {
            guard FilePathKey.matches(request.app, entry.path), ownsAppLibraryEntry(entry) else { return false }
        }
        if let id = request.appInspection {
            guard let ready = appInspection.phase.ready, ready.id == id, FilePathKey.matches(ready.report.application.path, request.app) else { return false }
            if case .live(let app) = entry, !app.matchesInspection(of: ready.report.application) { return false }
        }
        if request.source == "native-left-behind" {
            guard request.appInspection != nil, appInspection.phase.ready?.report.applicationMissing == true,
                  let selection = removedApps.selection, appInspection.presenceSelection == selection else { return false }
        }
        return true
    }

    func ownsAppLibraryEntry(_ entry: ApplicationLibraryEntry) -> Bool {
        section == .apps && appsState.page == .library && FilePathKey.matches(appsState.selectedPath, entry.path) &&
            appsState.entry(at: entry.path) == entry
    }

    func showApplicationFromReview(_ scope: AppReviewScope, earlierBundleId: String? = nil) {
        let bundleId = [scope.bundleId, earlierBundleId].compactMap { $0 }.first { !$0.isEmpty }
        let destination = InstalledAppsState.ReviewDestination(name: scope.name, path: scope.path, bundleId: bundleId)
        if let checked = appInspection.phase.ready,
           destination.matches(path: checked.report.application.path, bundleId: checked.report.application.bundleId) {
            appInspection.needsRecheck(id: checked.id)
        }
        if scope.applicationMissing {
            removedApps.returnToReviewedApp(destination)
            if section == .apps, appsState.page == .leftovers, removedApps.selected == nil,
               appInspection.presenceSelection != nil {
                appInspection.cancel()
            }
            showAppsPage(.leftovers)
        } else {
            appsState.returnToReviewedApp(destination)
            showAppsPage(.library)
        }
    }

    func showScannedAppInventory() async {
        guard let client, status?.last != nil, !working else { return }
        let request = UUID(); appsState.sourceRequest = request
        cancelPageLoad()
        await appInspection.stop()
        do {
            let response: AppsResponse = try await client.get("/apps")
            guard self.client === client, section == .apps, appsState.page == .library, appsState.sourceRequest == request, !Task.isCancelled else { return }
            apps = response.apps
            appsState.showsDiskScan = true
            supportsAppRemovalSelection = engineCapabilities.contains("selective-app-removal-v1")
        } catch { if self.client === client, appsState.sourceRequest == request, !Task.isCancelled { self.error = error.localizedDescription } }
    }

    func showLiveAppLibrary() {
        appsState.sourceRequest = UUID()
        appsState.showsDiskScan = false
        if appsState.catalogue == nil { Task { await load(force: true) }; return }
        if case .live(let app) = appsState.entry(at: appsState.selectedPath) { inspectApplication(app) }
    }
}
