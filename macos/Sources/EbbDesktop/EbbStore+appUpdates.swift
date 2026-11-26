import AppKit
import EbbRuntime

extension EbbStore {
    func showAppsPage(_ page: AppsPage) {
        if appsState.page != page { brewState.cancelReview(); cancelPageLoad(); appInspection.cancel() }
        appsState.page = page
        section = .apps
    }
    func reviewAppUpdate(_ package: BrewPackage) async {
        guard !working, status?.sandboxed == false, !brewState.inventoryNeedsRefresh,
              appUpdates.installedPackage(package.id) == package else { return }
        showAppsPage(.updates); appUpdates.show(package.id)
        await brewState.prepare(package)
    }
    func openAppStore() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.AppStore") else {
            error = "The App Store couldn’t be found on this Mac."; return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { [weak self] _, failure in
            if failure != nil { DispatchQueue.main.async { self?.error = "The App Store couldn’t be opened." } }
        }
    }
}
