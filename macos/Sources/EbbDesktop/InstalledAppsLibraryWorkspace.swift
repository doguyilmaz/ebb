import EbbCore
import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

struct InstalledAppsLibraryWorkspace: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: InstalledAppsState
    @StateObject private var activity: AppActivity
    @StateObject private var freshness: AppLibraryFreshnessState
    @State private var exporting = false
    @State private var hasCompleteWatch = false

    init(store: EbbStore, activity: AppActivity?, freshness: AppLibraryFreshnessState?) {
        self.store = store
        state = store.appsState
        _activity = StateObject(wrappedValue: activity ?? AppActivity())
        _freshness = StateObject(wrappedValue: freshness ?? AppLibraryFreshnessState())
    }

    var body: some View {
        InstalledAppsLibraryPane(store: store, state: state, activity: activity, freshness: freshness, exporting: exporting) { format, entries, fromScan in
            Task { await export(format, entries: entries, fromScan: fromScan) }
        }
        .onAppear { state.reconcileSelection() }
        .task(id: libraryWatchKey) { await observeLibrary() }
        .onReceive(Just(canRefreshQuietly)) { freshness.setEligible($0) }
        .onReceive(freshness.$phase) { phase in
            switch phase {
            case .watching: hasCompleteWatch = freshness.omittedPaths.isEmpty
            case .refreshing: break
            case .off, .preparing, .needsRefresh: hasCompleteWatch = false
            }
        }
        .onChange(of: state.catalogueReadID) { _ in freshness.didReadCatalogue() }
        .task(id: store.libraryInspectionPath.map(FilePathKey.init)) {
            guard !Task.isCancelled, let app = store.selectedAppForInspection else { return }
            store.inspectApplication(app)
        }
    }

    private var canRefreshQuietly: Bool {
        store.section == .apps && state.page == .library && !store.loading && !store.working &&
            store.reviewPlan == nil && !state.choosingApplication
    }
    private var libraryWatchKey: AppLibraryWatchKey {
        guard store.section == .apps, state.page == .library || hasCompleteWatch,
              state.usesLiveCatalogue, store.supportsDirectAppInspection,
              let client = store.client, let catalogue = state.catalogue else { return .off }
        return AppLibraryWatchKey(client: ObjectIdentifier(client), paths: FilePathSet(catalogue.locations + state.chosenPaths).sortedPaths())
    }
    private func observeLibrary() async {
        let key = libraryWatchKey
        guard let client = store.client, key.client == ObjectIdentifier(client), !key.paths.isEmpty else { await freshness.stop(); return }
        let paths = state.chosenPaths
        freshness.setEligible(canRefreshQuietly)
        await freshness.observe(paths: key.paths) { [weak store] in
            guard let store else { return .retired }
            return try await store.refreshLiveAppLibrary(client: client, paths: paths)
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
