import EbbCore
import Foundation

@MainActor
struct CleanupReviewDraft {
    let id = UUID()
    private let client: EbbClient
    private let visit: UUID
    private let scope: CleanupReviewScope
    private let checkedIDs: Set<String>?
    private let inspectionKey: String?
    private let inspectionID: UUID

    init(store: EbbStore, client: EbbClient, scope: CleanupReviewScope, checkedIDs: Set<String>?, inspectionKey: String?) {
        self.client = client
        visit = store.workspaceVisit
        self.scope = scope
        self.checkedIDs = checkedIDs
        self.inspectionKey = inspectionKey
        inspectionID = store.findingsState.inspectionID
    }

    func isInWorkspace(_ store: EbbStore) -> Bool {
        store.client === client && store.section == .findings && store.workspaceVisit == visit
    }

    func owns(in store: EbbStore) -> Bool {
        guard isInWorkspace(store), store.reviewPlan == nil, store.canReviewCleanupFindings, !store.loading else { return false }
        let current = store.cleanupReviewScope
        if let checkedIDs {
            // Filters change the visible list. The checked review spans all filters.
            return store.selectedFindings == checkedIDs && current.readID == scope.readID &&
                current.revision == scope.revision && current.scanID == scope.scanID
        }
        guard current == scope else { return false }
        guard let inspectionKey else { return true }
        return store.findingsState.inspectedKey == inspectionKey && store.findingsState.inspectionID == inspectionID
    }
}

struct CleanupReviewPreparation {
    let draft: CleanupReviewDraft
    let itemCount: Int
    let itemTitle: String?
    var isCancelling = false

    var title: String {
        if isCancelling { return "Cancelling review…" }
        let count = itemCount.formatted()
        return itemCount == 1 ? "Checking 1 cleanup item…" : "Checking \(count) cleanup items…"
    }
}
