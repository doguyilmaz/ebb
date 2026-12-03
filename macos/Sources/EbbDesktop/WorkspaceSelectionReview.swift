import EbbCore
import Foundation

/// The checked draft visible when a file detail, workspace or status bar requests review.
@MainActor
struct WorkspaceSelectionReview {
    private let client: EbbClient
    private let visit: UUID
    private let selectionRevision: UInt64
    private let scanID: String?
    private let resultsRevision: Int
    private let selectedFindingRead: UUID?
    private let expandedChart: WorkspaceChart?
    private let detailPresentation: UUID
    private let request: PlanRequest

    init?(store: EbbStore, section: SidebarSection) {
        guard let client = store.client, store.section == section, !store.working, store.reviewPlan == nil,
              !store.selectedPaths.isEmpty || !store.selectedFindings.isEmpty,
              store.selectedFindings.isEmpty || store.canReviewCleanupFindings else { return nil }
        self.client = client
        scanID = store.status?.last?.id
        resultsRevision = store.resultsRevision
        visit = store.workspaceVisit
        selectionRevision = store.cleanupSelectionRevision
        selectedFindingRead = store.selectedFindings.isEmpty ? nil : store.findingsState.read.id
        expandedChart = store.expandedChart
        detailPresentation = store.exploreState.detailPresentationID
        request = store.cleanupSelection
    }

    init?(store: EbbStore, detailPath: String) {
        guard let target = store.exploreState.detailTarget, target.recordedItem == nil,
              target.path.utf8.elementsEqual(detailPath.utf8), store.status?.last != nil,
              store.currentSavedLocationIssue == nil else { return nil }
        self.init(store: store, section: store.section)
    }

    func isPresented(in store: EbbStore) -> Bool {
        store.client === client && store.workspaceVisit == visit && store.reviewPlan == nil &&
            store.cleanupSelectionRevision == selectionRevision && store.expandedChart == expandedChart &&
            store.exploreState.detailPresentationID == detailPresentation && store.status?.last?.id == scanID
    }

    func owns(in store: EbbStore) -> Bool {
        guard isPresented(in: store), store.resultsRevision == resultsRevision else { return false }
        if let selectedFindingRead {
            return store.canAnnotateCleanupFindings && store.findingsState.read.id == selectedFindingRead
        }
        return true
    }

    func open(in store: EbbStore) async {
        await store.plan(request, workspaceSelection: self)
    }
}

/// Binds a deferred review to the draft and scan that actually produced it.
@MainActor
struct SavedSelectionContext {
    private weak var client: EbbClient?
    private let scanID: String
    private let resultsRevision: Int
    private let selectionRevision: UInt64
    private let findingRead: UUID?

    init?(store: EbbStore) {
        guard store.supportsReviewLifecycle, let client = store.client, let scanID = store.status?.last?.id else { return nil }
        self.client = client
        self.scanID = scanID
        resultsRevision = store.resultsRevision
        selectionRevision = store.cleanupSelectionRevision
        findingRead = store.selectedFindings.isEmpty ? nil : store.findingsState.read.id
    }

    func matches(_ store: EbbStore) -> Bool {
        client != nil && store.client === client && store.status?.last?.id == scanID &&
            store.cleanupSelectionRevision == selectionRevision && store.resultsRevision == resultsRevision &&
            (findingRead == nil || (store.canReviewCleanupFindings && store.findingsState.read.id == findingRead))
    }
}
