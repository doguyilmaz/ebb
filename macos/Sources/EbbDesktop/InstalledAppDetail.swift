import EbbCore
import SwiftUI

struct InstalledAppDetail: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var activity: AppActivity
    let app: InstalledApp
    @StateObject private var removal: AppRemovalState
    @State private var fileNavigation = AppFileFilterNavigation()

    init(store: EbbStore, activity: AppActivity, app: InstalledApp) {
        self.store = store
        self.activity = activity
        self.app = app
        let state = store.appsState
        let path = app.path
        _removal = StateObject(wrappedValue: AppRemovalState(app: app, selection: state.removalChoice(for: path), selectionChanged: { [weak state] source, selected in
            guard let state, case .scanned(let current) = state.entry(at: source.path),
                  current.sameSavedInstallation(as: source), current == source else { return }
            state.rememberRemovalChoice(selected, for: source.path)
        }))
    }

    private var running: Bool { activity.runningPaths.contains(app.path) }
    private var selected: Set<String> { removal.selected.intersection(removal.inventory.removablePaths) }
    private var canChooseFiles: Bool { !app.apple && !store.working && store.client != nil && store.reviewPlan == nil }

    var body: some View {
        AppFileEvidenceWorkspace(inventory: removal.inventory, isCurrent: !store.working && store.client != nil,
            draft: .init(selected: selected, change: changeEvidenceSelection),
            helpers: .init(store: store, appPath: app.path, appName: app.name), files: fileWorkspace)
            .onChange(of: app) { removal.update($0) }
    }

    private func changeEvidenceSelection(_ node: AppFileNode, _ included: Bool) {
        guard !app.apple, !store.working, store.reviewPlan == nil, store.client != nil,
              store.ownsAppLibraryEntry(.scanned(app)),
              let next = removal.inventory.changingSelection(removal.selected, file: node, included: included) else { return }
        removal.selected = next
    }

    private func fileWorkspace(covered: Bool, inspect: @escaping (AppFileEvidenceRoute) -> Void, openHelpers: @escaping () -> Void) -> some View {
        let selected = self.selected
        return VStack(spacing: 0) {
            AppDetailHeader(path: app.path, name: app.name, version: app.version, bundleID: app.bundleId, iconRevision: app.version,
                            installationHint: store.appsState.listing.installationHint(for: app.path)) {
                AppDetailStorage(app: DiskFormat.bytes(app.bytes), data: DiskFormat.bytes(app.leftoverBytes))
            } actions: {
                Button("Show in Finder") { store.reveal(app.path) }
                AppUpdateLink(store: store, app: app)
                AppBackgroundHelpersButton(open: openHelpers)
                if !app.apple && !removal.inventory.resetPaths.isEmpty {
                    Button("Review reset…") {
                        prepareReview(paths: removal.inventory.resetPaths, source: "native-app-reset")
                    }.disabled(activity.isChecking || running || store.working || !store.supportsAppRemovalSelection)
                        .help("Review app settings and data. The app, helpers, browser connections and recent document history stay in place.")
                }
                if app.apple {
                    Label("Apple app · kept", systemImage: "lock").foregroundStyle(EbbTheme.muted)
                }
            } status: {
                HStack {
                    Label(store.status?.last.map { "Scanned " + DiskFormat.scanTime($0.time) } ?? "From your disk scan",
                          systemImage: "internaldrive")
                        .font(EbbTheme.body.weight(.medium)).lineLimit(1)
                        .help(store.status?.last.map { DiskFormat.dateWithSeconds($0.time) } ?? "Saved disk scan")
                    Spacer()
                    Text(scanSummary)
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                }
            }
            WorkspaceDivider()
            AppFileFilterBar(filter: $fileNavigation.filter, selection: selected, inventory: removal.inventory, canSelect: canChooseFiles) { preset in
                guard canChooseFiles, store.ownsAppLibraryEntry(.scanned(app)) else { return }
                removal.selected = preset?.paths(in: removal.inventory) ?? []
            }
            WorkspaceDivider()
            AppFilesFilteredView(inventory: removal.inventory, selection: $removal.selected, filter: fileNavigation.filter,
                                 reveal: store.reveal, selectionEnabled: !store.working, covered: covered, inspect: inspect)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            WorkspaceDivider()
            let hidden = fileNavigation.filter.hiddenSelectionCount(in: removal.inventory, selection: selected)
            InstalledAppRemovalFooter(app: app, selected: selected, hasReviewableFiles: !removal.inventory.removablePaths.isEmpty, bytes: removal.inventory.bytes(in: selected), running: running, working: store.working, supportsRemoval: store.supportsAppRemovalSelection, canReconnect: store.canReconnect, engineVersion: store.status?.version ?? "unknown",
                selectionLink: fileNavigation.selectionLink(hiddenCount: hidden), toggleSelection: { fileNavigation.toggleSelectionView() }, checkingActivity: activity.isChecking, review: {
                guard selected == self.selected else { return }
                prepareReview(paths: selected, source: selected.contains(app.path) ? "native-apps" : "native-app-reset")
            }, quit: { activity.requestQuit(path: app.path) }, reconnect: { Task { await store.reconnect() } })
        }
    }

    private var scanSummary: String {
        if app.apple { return "Apple app and data stay kept" }
        if let protection = app.cleanupProtection { return protection.title }
        if !app.sharedPaths.isEmpty { return "Shared data stays on your Mac" }
        switch app.leftovers.count {
        case 0: return "No related files found"
        case 1: return "1 related location"
        default: return "\(app.leftovers.count.formatted()) related locations"
        }
    }

    private func prepareReview(paths: Set<String>, source: String) {
        guard !paths.isEmpty, let owner = store.client, !activity.isChecking, !running else { return }
        let request = PlanRequest(app: app.path, appPaths: paths.sorted(), source: source)
        Task {
            guard store.client === owner, !activity.isChecking, !running else { return }
            await store.plan(request, appEntry: .scanned(app))
        }
    }
}
