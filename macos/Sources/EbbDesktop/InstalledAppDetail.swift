import EbbCore
import SwiftUI

struct InstalledAppDetail: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var activity: AppActivity
    let app: InstalledApp
    @StateObject private var removal: AppRemovalState

    init(store: EbbStore, activity: AppActivity, app: InstalledApp) {
        self.store = store
        self.activity = activity
        self.app = app
        _removal = StateObject(wrappedValue: AppRemovalState(app: app))
    }

    private var running: Bool { activity.runningPaths.contains(app.path) }
    private var selected: Set<String> { removal.selected.intersection(removal.inventory.removablePaths) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 16) {
                    InstalledAppIcon(path: app.path, name: app.name, size: 58)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(app.name).font(.system(size: 23, weight: .semibold)).lineLimit(2).help(app.name)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(app.version.map { "Version " + $0 } ?? "Application")
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1).help(app.bundleId).textSelection(.enabled)
                    }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 80)
                    VStack(alignment: .trailing, spacing: 5) {
                        Text(DiskFormat.bytes(app.bytes + app.leftoverBytes)).font(EbbTheme.number(24)).monospacedDigit().fixedSize()
                        Text("App + files").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                    }
                }
                HStack(spacing: 14) {
                    Button("Show in Finder") { store.reveal(app.path) }
                    if !app.apple && !removal.inventory.dataPaths.isEmpty {
                        Button("Reset app…") {
                            removal.selected = removal.inventory.dataPaths
                            Task { await store.plan(.init(app: app.path, appPaths: selected.sorted(), source: "native-app-reset")) }
                        }.disabled(running || store.working || !store.supportsAppRemovalSelection)
                            .help("Keep the application and review its settings and data for removal")
                    }
                    if app.apple {
                        Label("Apple app · kept", systemImage: "lock").foregroundStyle(EbbTheme.muted)
                    } else if running {
                        Button("Quit app") { activity.requestQuit(path: app.path) }.help("Ask \(app.name) to quit normally")
                        Text("Running · quit before removal").foregroundStyle(EbbTheme.orange)
                    }
                    Spacer(minLength: 0)
                }.font(.system(size: 13))
                if !store.supportsAppRemovalSelection {
                    HStack(spacing: 12) {
                        Text("App removal needs a newer ebb. This window is using version \(store.status?.version ?? "unknown"). Close the older ebb app or update its background service, then reconnect.")
                            .font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button("Reconnect") { Task { await store.reconnect() } }
                            .disabled(store.cleaning || store.busyAction != nil)
                            .help("Discover the running engine again, or start the one bundled with this app")
                    }.padding(12).background(EbbTheme.paleOrange, in: RoundedRectangle(cornerRadius: 8))
                }
            }.padding(22)
            Divider()
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Files to remove").font(.system(size: 15, weight: .semibold))
                    Text(app.apple ? "Apple apps and their data stay on your Mac." : "Choose what goes. Shared data stays on your Mac.")
                        .font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                }
                Spacer(minLength: 12)
                Menu("Select…") {
                    Button("App and related files") { removal.selected = removal.inventory.removablePaths }
                    Button("App data only — keep the app") { removal.selected = removal.inventory.dataPaths }
                    Button("Caches only") { removal.selected = removal.inventory.cachePaths }
                    Divider()
                    Button("Deselect all") { removal.selected = [] }
                }.fixedSize().disabled(app.apple)
            }.padding(.horizontal, 22).padding(.vertical, 14)
            AppFilesOutline(inventory: removal.inventory, selection: $removal.selected, reveal: store.reveal)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if app.leftovers.isEmpty {
                Text("No related files were found in this scan.")
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.muted).padding(.horizontal, 22).padding(.bottom, 12)
            }
            Divider()
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(selected.count.formatted()) selected · \(DiskFormat.bytes(removal.inventory.bytes(in: selected)))")
                        .font(.system(size: 15, weight: .semibold)).monospacedDigit()
                    Text(selected.contains(app.path) ? "Move to Trash · you can put items back" : selected.isEmpty ? "Select files above to review removal" : "App stays · selected data moves to Trash")
                        .font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                }
                Spacer(minLength: 10)
                Button("Review removal…") {
                    Task { await store.plan(.init(app: app.path, appPaths: selected.sorted(), source: "native-apps")) }
                }.buttonStyle(.borderedProminent).controlSize(.large).tint(EbbTheme.green)
                    .disabled(selected.isEmpty || store.working || running || app.apple || !store.supportsAppRemovalSelection)
            }.padding(20).background(EbbTheme.panel)
        }
        .onChange(of: app) { removal.update($0) }
    }
}
