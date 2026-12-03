import AppKit
import EbbRuntime

extension EbbStore {
    func showAppsPage(_ page: AppsPage) {
        if appsState.page != page {
            brewState.cancelReview()
            cancelPageLoad()
            appsState.page = page
            if !startInspectionOnAppsPageEntry() { appInspection.cancel() }
        }
        if section != .apps { section = .apps }
    }
    func reviewAppUpdate(_ package: BrewPackage, from executable: String) async {
        guard !working, status?.sandboxed == false, !brewState.inventoryNeedsRefresh, package.canUpgrade,
              brewState.inventory?.executable == executable,
              appUpdates.installedPackage(package.id) == package else { return }
        showAppsPage(.updates); appUpdates.show(package.id)
        await brewState.prepare(package)
    }
    func showAppPackageChange(_ change: BrewLastPackageChange) {
        guard brewState.lastAppPackageChange?.id == change.id else { return }
        if appUpdates.installedPackage(change.package.id) != nil {
            appUpdates.selectedID = change.package.id
        } else {
            brewState.showLastPackageChange(change)
            section = .homebrew
        }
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
