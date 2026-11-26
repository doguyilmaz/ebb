import AppKit
import EbbCore
import UniformTypeIdentifiers

extension EbbStore {
    func chooseApplication() async {
        guard !appsState.choosingApplication else { return }
        appsState.choosingApplication = true
        defer { appsState.choosingApplication = false }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.prompt = "Review app"
        panel.message = supportsDirectAppInspection ? "Choose an app to review its files. A full disk scan isn’t needed." : "Choose an application from your scanned locations."
        if await panel.begin() == .OK, let url = panel.url { openApplication(url) }
    }

    func openApplication(_ url: URL, expectedInstallerIdentity: ApplicationMetadata? = nil) {
        guard ApplicationIntake.accepts(url) else {
            error = "Choose one local application bundle (.app)."
            return
        }
        let alreadyOpen = section == .apps && appsState.page == .library
        appsState.pendingURL = url
        appsState.pendingInstallerIdentity = expectedInstallerIdentity
        showAppsPage(.library)
        if supportsDirectAppInspection {
            appsState.sourceRequest = UUID()
            appsState.showsDiskScan = false
            guard appsState.includeChosenPath(url.standardizedFileURL.path) else {
                appsState.pendingURL = nil
                error = "This session already includes 31 chosen locations. Reconnect to start a new app review session."
                return
            }
            Task { await load(force: true) }
            return
        }
        if pages.loadedSections.contains(.apps) { resolvePendingApplication() }
        else if alreadyOpen, client != nil, pages.task == nil { Task { await load() } }
    }

    func resolvePendingApplication() {
        guard let url = appsState.pendingURL else { return }
        let expected = appsState.pendingInstallerIdentity
        appsState.pendingURL = nil
        if supportsDirectAppInspection {
            guard case .live(let app) = appsState.entry(at: url.standardizedFileURL.path) else {
                error = "This app couldn’t be read. Check its location and permissions, then choose it again."
                return
            }
            if let expected, !ApplicationIntake.matchesInstallerIdentity(expected, app) {
                error = "The app at this location changed. Check the installer records again before opening its details."
                return
            }
            appsState.filter = ""
            appsState.selectedPath = app.path
            inspectApplication(app, force: true)
            return
        }
        if expected != nil { return }
        switch ApplicationIntake.match(url, apps: apps) {
        case .found(let path):
            appsState.filter = ""
            appsState.selectedPath = path
        case .notScanned:
            error = "This app is not in the scan. Scan its containing folder, then choose it again."
        case .invalid:
            error = "Choose one local application bundle (.app)."
        }
    }
}
