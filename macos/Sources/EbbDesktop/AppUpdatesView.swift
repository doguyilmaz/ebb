import EbbRuntime
import SwiftUI

struct AppUpdatesView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: AppUpdatesState
    @ObservedObject private var catalog: BrewState
    @State private var showError = false
    init(store: EbbStore) { self.store = store; state = store.appUpdates; catalog = store.brewState }
    private var allowed: Bool { store.status?.sandboxed == false && !store.working }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Homebrew apps").font(EbbTheme.heading)
                        .help(catalog.inventory?.catalogRefreshedAt.map { "Update information refreshed " + $0.formatted(date: .abbreviated, time: .shortened) } ?? "Update information hasn’t been refreshed here yet")
                    HStack(spacing: 8) {
                        if catalog.work != nil { ProgressView().controlSize(.small).frame(width: 16) }
                        Text(updateStatus).help(catalog.statusTitle)
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(2)
                        if catalog.error != nil { Button { showError = true } label: { Image(systemName: "info.circle") }.buttonStyle(.borderless).help("Show update details").accessibilityLabel("Show update error details").popover(isPresented: $showError) { MaintenanceFailureDetails(message: catalog.error ?? "") } }
                    }
                }
                Spacer(minLength: 0)
                ZStack(alignment: .trailing) {
                    HStack(spacing: 12) {
                        Button(catalog.needsResultVerification ? "Verify result" : "Read installed versions") { Task { if allowed { await catalog.read() } } }
                            .disabled(!allowed)
                        Button("Check for updates…") { Task { if allowed { await catalog.prepare(nil) } } }
                            .buttonStyle(EbbButtonStyle(tone: .primary)).disabled(!allowed || catalog.inventoryNeedsRefresh)
                    }.opacity(catalog.isRunning ? 0 : 1).allowsHitTesting(!catalog.isRunning).accessibilityHidden(catalog.isRunning)
                    if catalog.isRunning { Button(catalog.work == .stopping ? "Stopping…" : "Stop") { catalog.requestStop() }.disabled(catalog.work == .stopping) }
                }.frame(width: 338, alignment: .trailing)
            }.padding(.horizontal, 24).frame(height: 68)
            Divider()
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    VStack(spacing: 12) {
                        EbbSearchField(prompt: "Find a managed app", text: $state.query)
                        HStack {
                            Text("\(state.listing.count) shown").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                            Spacer(minLength: 0)
                            Picker("Show app updates", selection: $state.filter) { ForEach(AppUpdateFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.labelsHidden().frame(width: 188)
                        }
                    }.padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 12)
                    BrewPackageList(state: state, activity: catalog.packageActivity)
                }.frame(width: 345)
                Divider()
                if let selected = state.selected {
                    BrewPackageInspector(package: selected, enabled: allowed, needsRead: catalog.inventoryNeedsRefresh,
                                         inventoryShowsEarlierRead: catalog.inventoryShowsEarlierRead, activity: catalog.packageActivity,
                                         reveal: store.reveal, manage: { operation in
                        Task { if allowed { await catalog.prepare(operation, for: selected) } }
                    }) { Task { if allowed { await catalog.prepare(selected) } } }
                } else {
                    EmptyState(title: emptyTitle, message: emptyMessage, symbol: "arrow.down.app") {
                        if state.hasInventory && state.filter == .updates { Button("Show managed apps") { state.filter = .managed } }
                    }
                }
            }
            Divider()
            HStack(spacing: 12) {
                Text("Checks apps managed by Homebrew. Other apps use their own updater or the App Store.")
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Other packages…") { store.section = .homebrew }.buttonStyle(.borderless).font(.system(size: 12)).fixedSize()
                Button("Open App Store") { store.openAppStore() }.font(.system(size: 13)).fixedSize()
            }.padding(.horizontal, 24).frame(height: 54)
        }.background(EbbTheme.paper)
    }
    private var updateStatus: String {
        if catalog.work == nil && store.status?.sandboxed != false {
            return "App update actions are unavailable in Demo or before connecting."
        }
        let heading = catalog.work == nil ? catalog.packageResultHeading : catalog.packageStatusHeading
        if let heading, let package = catalog.operationPackage {
            return "\(heading) · \(package.name)"
        }
        if catalog.work == nil && !state.hasInventory && catalog.error == nil && !catalog.inventoryNeedsRefresh {
            return "Choose how to read update information."
        }
        return catalog.statusTitle
    }

    private var emptyTitle: String { !state.hasInventory ? "App updates, without a disk scan" : state.listing.isEmpty && !state.query.isEmpty ? "No matching managed apps" : state.filter == .updates ? "No app updates reported" : "No managed apps reported" }
    private var emptyMessage: String {
        if !state.hasInventory { return "Read Homebrew’s installed versions or review a check for new update information. Homebrew may fetch missing metadata." }
        if !state.query.isEmpty { return "Try another app name, version or location." }
        return "This view uses Homebrew’s available information. Apps that update themselves may already be current; other update sources aren’t checked here."
    }
}
