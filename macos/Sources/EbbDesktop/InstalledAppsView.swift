import EbbCore
import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

struct InstalledAppsView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: InstalledAppsState
    @ObservedObject private var updates: AppUpdatesState
    @ObservedObject private var removed: RemovedAppsState
    @StateObject private var activity: AppActivity
    @StateObject private var freshness: AppLibraryFreshnessState
    @State private var dropTarget = false
    @State private var exporting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(store: EbbStore, activity: AppActivity? = nil, freshness: AppLibraryFreshnessState? = nil) {
        self.store = store; state = store.appsState; updates = store.appUpdates; removed = store.removedApps
        _activity = StateObject(wrappedValue: activity ?? AppActivity())
        _freshness = StateObject(wrappedValue: freshness ?? AppLibraryFreshnessState())
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 20) {
                EbbPageHeading(title: "Apps", subtitle: subtitle)
                Spacer(minLength: 0)
                Picker("Apps view", selection: Binding(get: { state.page }, set: { store.showAppsPage($0) })) {
                    Text("Library").tag(AppsPage.library)
                    Text("Left behind" + (removed.count > 0 ? " · \(removed.count)" : "")).tag(AppsPage.leftovers)
                    Text("Updates" + (updates.hasInventory && updates.reportedCount > 0 ? " · \(updates.reportedCount)" : "")).tag(AppsPage.updates)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 350)
            }.frame(height: 58).padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 10)
            ZStack {
                libraryPane.opacity(state.page == .library ? 1 : 0)
                    .allowsHitTesting(state.page == .library).disabled(state.page != .library)
                    .accessibilityElement(children: .contain).accessibilityHidden(state.page != .library)
                if state.page == .updates { AppUpdatesView(store: store).transition(.opacity) }
                if state.page == .leftovers { RemovedAppsView(store: store).transition(.opacity) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .modifier(StorageWorkspacePanel())
                .padding(.horizontal, StorageWorkspaceLayout.inset)
                .padding(.bottom, StorageWorkspaceLayout.bottomInset)
                .animation(EbbMotion.fade(reduceMotion: reduceMotion), value: state.page)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14).stroke(EbbTheme.tide, lineWidth: 2).padding(12).opacity(dropTarget ? 1 : 0)
                .animation(EbbMotion.fade(reduceMotion: reduceMotion), value: dropTarget).allowsHitTesting(false)
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $dropTarget) { providers in
            ApplicationDropReceiver.receive(providers) { [weak store] result in
                switch result {
                case .success(let url): store?.openApplication(url)
                case .failure(let error): store?.error = error.localizedDescription
                }
            }
        }
        .onAppear { chooseInitialApp() }
        .task(id: state.page) { if store.client != nil { await store.load() } }
        .task(id: libraryWatchKey) { await observeLibrary() }
        .onReceive(Just(canRefreshQuietly)) { freshness.setEligible($0) }
        .onChange(of: state.catalogueReadID) { _ in freshness.didReadCatalogue() }
        .task(id: inspectionPath) {
            guard !Task.isCancelled, let path = inspectionPath, case .live(let app) = state.entry(at: path) else { return }
            store.inspectApplication(app)
        }
    }

    private var inspectionPath: String? {
        state.page == .library && state.usesLiveCatalogue && store.canInspectApplication ? state.selectedPath : nil
    }

    private var subtitle: String {
        switch state.page {
        case .library: "Choose an app to check its files and decide what stays."
        case .leftovers: "A quiet place to review files left behind."
        case .updates: "Review updates for apps managed by Homebrew."
        }
    }

    private var libraryPane: some View {
        InstalledAppsLibraryPane(store: store, state: state, activity: activity, freshness: freshness, exporting: exporting) { format, entries, fromScan in
            Task { await export(format, entries: entries, fromScan: fromScan) }
        }
    }

    private func chooseInitialApp() {
        if state.selectedPath == nil { state.selectedPath = state.listing.entries.first?.path }
    }

    private var canRefreshQuietly: Bool { !store.loading && !store.working && store.reviewPlan == nil && !state.choosingApplication }
    private var libraryWatchKey: AppLibraryWatchKey {
        guard state.page == .library, state.usesLiveCatalogue, store.supportsDirectAppInspection,
              let client = store.client, let catalogue = state.catalogue else { return .off }
        return AppLibraryWatchKey(client: ObjectIdentifier(client), paths: Array(Set(catalogue.locations + state.chosenPaths)).sorted())
    }
    private func observeLibrary() async {
        let key = libraryWatchKey
        guard let client = store.client, key.client == ObjectIdentifier(client), !key.paths.isEmpty else { await freshness.stop(); return }
        let paths = state.chosenPaths
        freshness.setEligible(canRefreshQuietly)
        await freshness.observe(paths: key.paths) { [weak store] in
            guard let store else { return .retired }
            return try await store.refreshObservedAppLibrary(client: client, paths: paths)
        }
    }

    private func export(_ format: AppExportFormat, entries: [ApplicationLibraryEntry], fromScan: Bool = false) async {
        guard !exporting else { return }
        exporting = true
        defer { exporting = false }
        let scan = store.status?.last
        let client = store.client
        let catalogue = (state.usesLiveCatalogue ? state.catalogue : nil).map { catalogue in
            ApplicationCatalogue(apps: entries.compactMap { if case .live(let app) = $0 { app } else { nil } }, locations: catalogue.locations, complete: catalogue.complete, issues: catalogue.issues, revision: catalogue.revision)
        }
        let report = store.appInspection.phase.displayed?.observation
        let panel = NSSavePanel()
        panel.allowedContentTypes = format == .csv ? [.commaSeparatedText] : [.json]
        panel.nameFieldStringValue = "ebb-apps." + format.rawValue
        panel.prompt = "Export"
        panel.message = fromScan || catalogue == nil ? "Applications and related file measurements from the last disk scan." : "Visible apps and their locations. Unchecked sizes are left blank."
        guard await panel.begin() == .OK, let url = panel.url else { return }
        do {
            if fromScan, let client {
                let response: AppsResponse = try await client.get("/apps")
                guard store.client === client else { throw CancellationError() }
                try await AppInventoryExporter.shared.write(apps: response.apps, scan: scan, format: format, to: url)
            } else if let catalogue {
                try await AppInventoryExporter.shared.write(catalogue: catalogue, inspection: report, format: format, to: url)
            } else {
                let apps = entries.compactMap { if case .scanned(let app) = $0 { app } else { nil } }
                try await AppInventoryExporter.shared.write(apps: apps, scan: scan, format: format, to: url)
            }
        }
        catch { store.error = error.localizedDescription }
    }
}
