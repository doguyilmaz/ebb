import AppKit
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

    func openApplication(_ url: URL) {
        guard ApplicationIntake.accepts(url) else {
            error = "Choose one local application bundle (.app)."
            return
        }
        let alreadyOpen = section == .apps && appsState.page == .library
        appsState.pendingURL = url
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
        appsState.pendingURL = nil
        if supportsDirectAppInspection {
            if let entry = appsState.listing.entries.first(where: { $0.path == url.standardizedFileURL.path }) {
                appsState.filter = ""; appsState.selectedPath = entry.path
            } else if let app = appsState.catalogue?.apps.first(where: { $0.path == url.standardizedFileURL.path }) {
                appsState.filter = ""; appsState.selectedPath = app.path
            } else { error = "This app couldn’t be read. Check its location and permissions, then choose it again." }
            if let app = appsState.catalogue?.apps.first(where: { $0.path == appsState.selectedPath }) { inspectApplication(app, force: true) }
            return
        }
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
