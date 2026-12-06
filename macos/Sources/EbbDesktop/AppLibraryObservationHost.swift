import Combine
import SwiftUI

/// The window owns the feed. A covered library can collect changes without reading the catalogue.
struct AppLibraryObservationHost: View {
    @ObservedObject private var store: EbbStore
    @ObservedObject private var state: InstalledAppsState
    private let freshness: AppLibraryFreshnessState
    @State private var generation: UInt = 0
    @State private var observing: AppLibraryWatchKey = .off
    @State private var retained: AppLibraryWatchKey = .off

    init(store: EbbStore, freshness: AppLibraryFreshnessState) {
        self.store = store
        state = store.appsState
        self.freshness = freshness
    }

    var body: some View {
        let key = libraryWatchKey
        Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
            .task(id: key) { await observeLibrary(key) }
            .task(id: libraryVisible) {
                guard libraryVisible, key.client != nil, retained == key,
                      await freshness.retainedDirectoriesChanged() else { return }
                generation &+= 1
            }
            .onReceive(Just(canRefreshQuietly)) { freshness.setEligible($0) }
            .onReceive(freshness.$phase) { phase in
                switch phase {
                case .watching: retained = freshness.omittedPaths.isEmpty ? observing : .off
                case .refreshing: break
                case .off, .preparing, .needsRefresh: retained = .off
                }
            }
            .onChange(of: state.catalogueReadID) { _ in freshness.didReadCatalogue() }
    }

    private var libraryVisible: Bool { store.section == .apps && state.page == .library }
    private var canRefreshQuietly: Bool {
        libraryVisible && !store.loading && !store.working &&
            store.reviewPlan == nil && !state.choosingApplication
    }
    private var libraryWatchKey: AppLibraryWatchKey {
        guard libraryVisible || retained.client != nil, state.usesLiveCatalogue, store.supportsDirectAppInspection,
              let client = store.client, let catalogue = state.catalogue else { return .off }
        let key = AppLibraryWatchKey(client: ObjectIdentifier(client), paths: FilePathSet(catalogue.locations + state.chosenPaths).sortedPaths(), generation: generation)
        return libraryVisible || retained == key ? key : .off
    }
    private func observeLibrary(_ key: AppLibraryWatchKey) async {
        guard !Task.isCancelled else { return }
        observing = key
        guard let client = store.client, key.client == ObjectIdentifier(client), !key.paths.isEmpty else { await freshness.stop(); return }
        freshness.setEligible(canRefreshQuietly)
        await freshness.observe(paths: key.paths) { [weak store] in
            guard let store else { return .retired }
            return try await store.refreshLiveAppLibrary(client: client, paths: store.appsState.chosenPaths)
        }
    }
}
