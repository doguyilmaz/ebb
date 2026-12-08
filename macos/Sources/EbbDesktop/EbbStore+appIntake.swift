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

    func openApplication(_ url: URL) {
        _ = openApplication(url, expectedInstallerIdentity: nil, peerPaths: [])
    }

    func openInstallerApplication(_ selected: ApplicationMetadata) -> Bool {
        guard client != nil, supportsDirectAppInspection, status?.sandboxed == false,
              let report = appsState.installerDiscovery.report else { return false }
        let copies = report.copies(of: selected)
        guard copies.contains(where: { ApplicationIntake.matchesInstallerIdentity(selected, $0) }) else {
            error = "The installer result changed. Choose a current result to open its details."
            return false
        }
        let known = Set(appsState.catalogue?.apps.map(\.path) ?? [])
        let peerPaths = copies.map(\.path).filter { $0 != selected.path && !known.contains($0) }
        return openApplication(URL(fileURLWithPath: selected.path), expectedInstallerIdentity: selected, peerPaths: peerPaths)
    }

    private func openApplication(_ url: URL, expectedInstallerIdentity: ApplicationMetadata?, peerPaths: [String]) -> Bool {
        guard ApplicationIntake.accepts(url) else {
            error = "Choose one local application bundle (.app)."
            return false
        }
        if supportsDirectAppInspection && !appsState.includeChosenPaths([url.standardizedFileURL.path] + peerPaths) {
            error = expectedInstallerIdentity == nil
                ? "This session already includes 31 chosen locations. Reconnect to start a new app review session."
                : "This session has room for up to 31 additional apps. Reconnect to check these copies together."
            return false
        }
        let alreadyOpen = section == .apps && appsState.page == .library
        appsState.pendingURL = url
        appsState.pendingInstallerIdentity = expectedInstallerIdentity
        showAppsPage(.library)
        if supportsDirectAppInspection {
            appsState.sourceRequest = UUID()
            appsState.showsDiskScan = false
            Task { await load(force: true) }
            return true
        }
        if pages.loadedSections.contains(.apps) { resolvePendingApplication() }
        else if alreadyOpen, client != nil, pages.task == nil { Task { await load() } }
        return true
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
            appsState.selectApp(app.path, revealing: true)
            inspectApplication(app, force: true)
            return
        }
        if expected != nil { return }
        switch ApplicationIntake.match(url, apps: apps) {
        case .found(let path):
            appsState.filter = ""
            appsState.selectApp(path, revealing: true)
        case .notScanned:
            error = "This app is not in the scan. Scan its containing folder, then choose it again."
        case .invalid:
            error = "Choose one local application bundle (.app)."
        }
    }
}
