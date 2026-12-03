import EbbRuntime
import SwiftUI

struct AppUpdatesView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: AppUpdatesState
    @ObservedObject private var catalog: BrewState
    @State private var showError = false
    @State private var listRevealRequest: UUID?
    init(store: EbbStore) { self.store = store; state = store.appUpdates; catalog = store.brewState }
    private var allowed: Bool { store.status?.sandboxed == false && !store.working }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Homebrew apps").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                        .help(catalog.inventory?.catalogRefreshedAt.map { "Update information refreshed " + $0.formatted(date: .abbreviated, time: .shortened) } ?? "Update information hasn’t been refreshed here yet")
                    HStack(spacing: 8) {
                        if catalog.work != nil { ProgressView().controlSize(.small).frame(width: 16) }
                        VStack(alignment: .leading, spacing: 3) {
                            statusHeading
                            if catalog.work != nil || catalog.packageActivity != nil || catalog.inventoryNeedsRefresh || catalog.error != nil {
                                Text(catalog.statusDetail).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                                    .lineLimit(1).help(catalog.statusDetail)
                            }
                        }
                        if let app = operationApp, app.id != state.selected?.id {
                            Button("View app", action: viewOperationApp).buttonStyle(.borderless)
                                .font(EbbTheme.caption).foregroundStyle(EbbTheme.tide).fixedSize()
                                .help(app.name)
                        }
                        if catalog.error != nil { Button { showError = true } label: { Image(systemName: "info.circle") }.buttonStyle(.borderless).help("Show update details").accessibilityLabel("Show update error details").popover(isPresented: $showError) { MaintenanceFailureDetails(message: catalog.error ?? "") } }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if catalog.isRunning {
                    VStack(alignment: .trailing, spacing: 5) {
                        BrewStopButton(state: catalog)
                        if let phase = catalog.phase {
                            BrewExecutionSteps(phase: phase, stopping: catalog.work == .stopping)
                        }
                    }.frame(height: 48, alignment: .topTrailing)
                } else if state.hasInventory {
                    HStack(spacing: 12) {
                        Button(readTitle, action: readInventory)
                            .disabled(!allowed)
                        Button("Check for updates…", action: checkForUpdates)
                            .buttonStyle(EbbButtonStyle(tone: .primary)).disabled(!allowed || catalog.inventoryNeedsRefresh)
                    }.fixedSize()
                }
            }.padding(.horizontal, 24).frame(height: 68)
            Divider()
            if state.hasInventory {
                browser
            } else {
                AppUpdatesStart(readTitle: readTitle, canRead: allowed, canRefresh: allowed && !catalog.inventoryNeedsRefresh,
                                read: readInventory, refresh: checkForUpdates)
            }
            Divider()
            HStack(spacing: 12) {
                if let change = catalog.lastAppPackageChange, change.package.id != state.selected?.id {
                    let installed = state.installedPackage(change.package.id) != nil
                    BrewLastPackageChangeButton(change: change, title: "Latest app change · " + change.package.name,
                                                actionTitle: installed ? "View app" : "View in Homebrew") {
                        store.showAppPackageChange(change)
                        if state.visiblePackages.index(of: change.package.id) != nil { listRevealRequest = UUID() }
                    }.font(EbbTheme.caption).id(change.id)
                } else {
                    Text("For other apps, use their updater or the App Store.")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button("Other packages…") { store.section = .homebrew }.buttonStyle(.borderless).font(.system(size: 12)).fixedSize()
                Button("Open App Store") { store.openAppStore() }.font(.system(size: 13)).fixedSize()
                    .help("For other apps, use their updater or the App Store.")
            }.padding(.horizontal, 24).frame(height: 54)
        }.background(EbbTheme.paper)
    }

    private var readTitle: String { catalog.needsResultVerification ? "Verify result" : "Read installed versions" }

    private func readInventory() {
        Task { if allowed { await catalog.read() } }
    }

    private func checkForUpdates() {
        Task { if allowed && !catalog.inventoryNeedsRefresh { await catalog.prepare(nil) } }
    }

    private var browser: some View {
        HStack(spacing: 0) {
            appList.frame(width: 345)
            Divider()
            if let selected = state.selected {
                let executable = catalog.inventory?.executable
                BrewPackageInspector(package: selected, enabled: allowed, needsRead: catalog.inventoryNeedsRefresh,
                                     inventoryShowsEarlierRead: catalog.inventoryShowsEarlierRead, activity: catalog.packageActivity,
                                     recentChange: catalog.recentChange(for: selected.id),
                                     reveal: store.reveal, manage: { operation in
                    Task {
                        guard canChange(selected, from: executable) else { return }
                        state.selectedID = selected.id
                        await catalog.prepare(operation, for: selected)
                    }
                }) {
                    Task {
                        guard canChange(selected, from: executable) else { return }
                        state.selectedID = selected.id
                        await catalog.prepare(selected)
                    }
                }
            } else {
                EmptyState(title: emptyTitle, message: emptyMessage, symbol: "arrow.down.app") {
                    if state.hasInventory && searching {
                        HStack(spacing: 12) {
                            if state.filter == .updates && !state.packages.isEmpty {
                                Button("Search all managed apps") { state.filter = .managed }
                            }
                            Button("Clear search") { state.query = "" }
                        }
                    } else if state.hasInventory && state.filter == .updates && !state.packages.isEmpty {
                        if state.updateScope != .all && state.reportedCount > 0 {
                            Button("Show reported updates") { state.showUpdates(.all) }
                        } else {
                            Button("Show managed apps") { state.filter = .managed }
                        }
                    }
                }
            }
        }
    }

    private var appList: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    EbbSearchField(prompt: "Find an app", text: $state.query)
                    Picker("Show app updates", selection: $state.filter) {
                        ForEach(AppUpdateFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.labelsHidden().frame(width: 148)
                }
                BrewUpdateScopeBar(counts: state.updateCounts, selection: state.filter == .updates ? state.updateScope : nil,
                                   earlierInventory: catalog.inventoryShowsEarlierRead, select: state.showUpdates)
            }.padding(.horizontal, 18).padding(.vertical, 9)
            WorkspaceDivider()
            BrewPackageList(state: state, revealRequest: listRevealRequest, activity: catalog.packageActivity)
                .overlay {
                    if state.selectedOutsideResults && state.listing.isEmpty {
                        Text(emptyTitle).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    }
                }
            WorkspaceDivider()
            HStack(spacing: 8) {
                if let app = state.selected, state.selectedOutsideResults {
                    Text("Open app is outside this list").lineLimit(1)
                    Spacer(minLength: 0)
                    Button("Show in list") {
                        state.show(app.id)
                        listRevealRequest = UUID()
                    }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).fixedSize()
                } else {
                    if state.hasInventory { Text("\(state.listing.count.formatted()) shown") }
                    Spacer(minLength: 0)
                }
            }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 18).frame(height: 34)
        }
    }

    private var operationApp: BrewPackage? {
        catalog.packageActivity.flatMap { state.installedPackage($0.packageID) }
    }

    private func viewOperationApp() {
        guard let app = operationApp else { return }
        state.selectedID = app.id
        if state.visiblePackages.index(of: app.id) != nil { listRevealRequest = UUID() }
    }

    private func canChange(_ app: BrewPackage, from executable: String?) -> Bool {
        allowed && !catalog.inventoryNeedsRefresh && catalog.inventory?.executable == executable &&
            state.selected?.id == app.id && state.installedPackage(app.id) == app
    }

    private var statusHeading: some View {
        Group {
            if store.status?.sandboxed == false || catalog.work != nil,
               let heading = catalog.work == nil ? catalog.packageResultHeading : catalog.packageStatusHeading,
               let package = catalog.operationPackage {
                HStack(spacing: 6) {
                    Text(heading).fontWeight(.semibold).fixedSize()
                    Text("·").accessibilityHidden(true)
                    Text(verbatim: package.name).lineLimit(1).truncationMode(.middle)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(heading) · \(package.name)")
            } else {
                Text(updateStatus).lineLimit(catalog.work == nil ? 2 : 1).truncationMode(.middle)
            }
        }
        .font(EbbTheme.caption)
        .foregroundStyle(EbbTheme.secondary)
        .help(catalog.statusTitle)
    }

    private var updateStatus: String {
        if catalog.work == nil {
            if store.status?.sandboxed == true { return "Homebrew actions are unavailable in Demo." }
            if store.status == nil { return "Connect to your Mac to read installed versions." }
        }
        return catalog.statusTitle
    }

    private var searching: Bool { !state.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var emptyTitle: String {
        if searching { return state.filter == .updates ? "No matching updates" : "No matching managed apps" }
        if state.packages.isEmpty { return "No managed apps reported" }
        if state.filter == .managed { return "No managed apps reported" }
        switch state.updateScope {
        case .all: return "No app updates reported"
        case .reviewable: return "No reviewable app updates"
        case .needsAttention: return "No app updates need attention"
        }
    }
    private var emptyMessage: String {
        if searching { return "Try another app name, version or location." }
        if state.packages.isEmpty { return "This Homebrew installation didn’t report any installed apps." }
        if state.updateScope != .all && state.reportedCount > 0 { return "Other updates are available under Reported." }
        return "This view uses Homebrew’s available information. Apps that update themselves may already be current; other update sources aren’t checked here."
    }
}
