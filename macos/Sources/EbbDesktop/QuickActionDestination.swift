import Foundation

enum QuickActionDestination {
    case task(WorkspaceQuickAction), chooseScanLocation, changes(SavedScanSource), refresh, service, help, search(QuickActionGroup)

    @MainActor func perform(in store: EbbStore) {
        switch self {
        case .task(let action): action.perform(in: store)
        case .chooseScanLocation: if !store.working { store.showStoragePicker = true }
        case .changes(let source): Task { await source.checkChanges(in: store) }
        case .refresh: Task { await store.refresh() }
        case .service: if store.reviewPlan == nil { store.showServiceSettings = true }
        case .help: store.showHelp = true
        case .search(let group):
            guard !store.showCommands else { return }
            store.commandSearchGroup = group
            store.showCommands = true
        }
    }
}
