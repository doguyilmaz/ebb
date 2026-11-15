import EbbCore
import Foundation

extension EbbStore {
    func inspectApplication(_ app: ApplicationMetadata, force: Bool = false) {
        guard supportsDirectAppInspection, let client,
              !scanRunning, !duplicateRunning, !cleaning, busyAction == nil,
              !maintenanceState.isRunning, !brewState.isRunning, !backgroundItemsState.isRunning else { return }
        if !force, appInspection.phase.path == app.path,
           appInspection.phase.isBusy || appInspection.phase.ready != nil { return }
        appInspection.inspect(app, client: client, paths: appsState.chosenPaths)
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
