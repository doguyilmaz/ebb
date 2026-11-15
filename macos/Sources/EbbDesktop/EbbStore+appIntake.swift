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
        panel.message = "Choose an application from your scanned locations."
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
        if pages.loadedSections.contains(.apps) { resolvePendingApplication() }
        else if alreadyOpen, client != nil, pages.task == nil { Task { await load() } }
    }

    func resolvePendingApplication() {
        guard let url = appsState.pendingURL else { return }
        appsState.pendingURL = nil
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
