import Foundation

enum QuickActionDestination {
    case task(WorkspaceQuickAction), changes(SavedScanSource), refresh, service, help, search

    @MainActor func perform(in store: EbbStore) {
        switch self {
        case .task(let action): action.perform(in: store)
        case .changes(let source): Task { await source.checkChanges(in: store) }
        case .refresh: Task { await store.refresh() }
        case .service: if store.reviewPlan == nil { store.showServiceSettings = true }
        case .help: store.showHelp = true
        case .search: store.showCommands = true
        }
    }
}
