import EbbCore
import SwiftUI

struct InstalledAppDetail: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var activity: AppActivity
    let app: InstalledApp
    @StateObject private var removal: AppRemovalState
    @State private var fileFilter = AppFileFilter()

    init(store: EbbStore, activity: AppActivity, app: InstalledApp) {
        self.store = store
        self.activity = activity
        self.app = app
        let state = store.appsState
        let path = app.path
        _removal = StateObject(wrappedValue: AppRemovalState(app: app, selection: state.removalChoice(for: path), selectionChanged: { [weak state] in state?.rememberRemovalChoice($0, for: path) }))
    }

    private var running: Bool { activity.runningPaths.contains(app.path) }
    private var selected: Set<String> { removal.selected.intersection(removal.inventory.removablePaths) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 16) {
                    InstalledAppIcon(path: app.path, name: app.name, size: 54, revision: app.version)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(app.name).font(.system(size: 20, weight: .semibold)).lineLimit(2).help(app.name)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(app.version.map { "Version " + $0 } ?? "Application")
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1).help(app.bundleId).textSelection(.enabled)
                    }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 70)
                    VStack(alignment: .trailing, spacing: 5) {
                        Text(DiskFormat.bytes(app.bytes + app.leftoverBytes)).font(EbbTheme.number(24)).monospacedDigit().fixedSize()
                        Text("App + files").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                    }
                }
                HStack(spacing: 14) {
                    Button("Show in Finder") { store.reveal(app.path) }
                    AppUpdateLink(store: store, app: app)
                    AppBackgroundHelpersButton(store: store, appPath: app.path, appName: app.name)
                    if !app.apple && !removal.inventory.dataPaths.isEmpty {
                        Button("Reset app…") {
                            removal.selected = removal.inventory.dataPaths
                            prepareReview(paths: selected, source: "native-app-reset")
                        }.disabled(running || store.working || !store.supportsAppRemovalSelection)
                            .help("Keep the application and review its settings and data for removal")
                    }
                    if app.apple {
                        Label("Apple app · kept", systemImage: "lock").foregroundStyle(EbbTheme.muted)
                    }
                    Spacer(minLength: 0)
                }.font(.system(size: 13))
                HStack {
                    Text("From your disk scan").font(.system(size: 14, weight: .medium))
                    Spacer()
                    Text(app.apple ? "Apple app and data stay kept" : "Shared data stays on your Mac")
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                }.frame(height: 38)
            }.padding(.horizontal, AppWorkspaceMetrics.inset).frame(height: AppWorkspaceMetrics.profileHeight)
                .background(EbbTheme.panel.opacity(0.5))
            Divider()
            AppFileFilterBar(filter: $fileFilter, selection: $removal.selected, inventory: removal.inventory, canSelect: !app.apple && !store.working)
            Divider().opacity(0.35)
            AppFilesFilteredView(inventory: removal.inventory, selection: $removal.selected, filter: fileFilter, reveal: store.reveal, selectionEnabled: !store.working)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if app.leftovers.isEmpty {
                Text("No related files were found in this scan.")
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.muted).padding(.horizontal, 22).padding(.bottom, 12)
            }
            Divider()
            InstalledAppRemovalFooter(app: app, selected: selected, bytes: removal.inventory.bytes(in: selected), running: running, working: store.working, supportsRemoval: store.supportsAppRemovalSelection, canReconnect: store.canReconnect, engineVersion: store.status?.version ?? "unknown", hiddenSelectedCount: fileFilter.hiddenSelectionCount(in: removal.inventory, selection: selected), review: {
                prepareReview(paths: selected, source: selected.contains(app.path) ? "native-apps" : "native-app-reset")
            }, quit: { activity.requestQuit(path: app.path) }, reconnect: { Task { await store.reconnect() } })
        }
        .onChange(of: app) { removal.update($0) }
    }

    private func prepareReview(paths: Set<String>, source: String) {
        let request = PlanRequest(app: app.path, appPaths: paths.sorted(), source: source)
        Task { await store.plan(request) }
    }
}
