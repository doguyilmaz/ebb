import Foundation

enum QuickActionDestination {
    case task(WorkspaceQuickAction), changes, refresh, service, help, search

    @MainActor func perform(in store: EbbStore) {
        switch self {
        case .task(let action): action.perform(in: store)
        case .changes:
            guard !store.working, store.status?.last != nil else { return }
            Task { await store.scan(root: store.status?.last?.root, full: false) }
        case .refresh: Task { await store.refresh() }
        case .service: if store.reviewPlan == nil { store.showServiceSettings = true }
        case .help: store.showHelp = true
        case .search: store.showCommands = true
        }
    }
}
