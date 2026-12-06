import EbbCore
import AppKit

extension EbbStore {
    func prepareCleanupReview(_ selection: CleanupReviewSelection, scope: CleanupReviewScope,
                              checkedIDs: Set<String>? = nil, inspectionKey: String? = nil, on client: EbbClient) async {
        guard !Task.isCancelled, section == .findings, self.client === client, cleanupReviewScope == scope,
              canReviewCleanupFindings, !working, !loading, !selection.isEmpty,
              checkedIDs == nil || checkedIDs == selectedFindings,
              inspectionKey == nil || inspectionKey == findingsState.inspectedKey else { return }
        let draft = CleanupReviewDraft(store: self, client: client, scope: scope, checkedIDs: checkedIDs, inspectionKey: inspectionKey)
        let itemTitle = selection.findingIDs.count == 1 ? findings.first { $0.id == selection.findingIDs[0] }?.title : nil
        cleanupReviewPreparation = CleanupReviewPreparation(draft: draft, itemCount: selection.findingIDs.count, itemTitle: itemTitle)
        defer { if cleanupReviewPreparation?.draft.id == draft.id { cleanupReviewPreparation = nil } }
        await plan(selection.request(scanID: scope.scanID), cleanupReviewDraft: draft)
    }

    var currentCleanupReviewPreparation: CleanupReviewPreparation? {
        guard let preparation = cleanupReviewPreparation, preparation.draft.isInWorkspace(self) else { return nil }
        return preparation
    }

    func cancelCleanupReviewPreparation(_ id: UUID) {
        guard var preparation = currentCleanupReviewPreparation, preparation.draft.id == id,
              !preparation.isCancelling else { return }
        // Receive and discard the plan if the service has already prepared it.
        // A transport cancellation could lose its ID while it enters the queue.
        preparation.isCancelling = true
        cleanupReviewPreparation = preparation
    }

    func reviewLocationIssue(for plan: Plan, observedIssue: SavedLocationIssue?, checking: Bool? = nil) -> SavedLocationIssue? {
        if let folder = plan.folderLocation {
            let isSelectedFolder = duplicateChoices.independentFolder == folder && duplicateChoices.independentFolderDisconnected
            return disconnectedFolderReview == plan.id || isSelectedFolder ? .searchFolderUnmounted(folder) : nil
        }
        guard let source = plan.scanLocation else { return nil }
        guard let saved = status?.last else { return .unavailable(source.path) }
        guard saved.root == source.path, saved.rootIdentity == source.identity else { return .changed(source.path) }
        if observedIssue?.root == saved.root { return observedIssue }
        return (checking ?? liveScan.checkingSavedLocation) ? .checking(saved.root) : nil
    }

    func canRecheckReviewLocation(for plan: Plan, issue: SavedLocationIssue) -> Bool {
        plan.folderLocation == nil && plan.scanLocation != nil && issue.canRecheck && currentSavedLocationIssue == issue &&
            reviewLocationIssue(for: plan, observedIssue: issue) == issue && engineCapabilities.contains("bound-scan-root-v1")
    }

    func recordReviewAccessDenial(for plan: Plan, on owner: EbbClient) -> SavedLocationIssue? {
        guard client === owner, let saved = status?.last, let source = plan.scanLocation,
              saved.root == source.path, saved.rootIdentity == source.identity else { return nil }
        markSavedLocationUnavailable(saved, failure: .accessDenied)
        return currentSavedLocationIssue
    }

    func finishReviewDismissal() {
        let owner = reviewLocationOwner
        reviewLocationOwner = nil
        if let owner, client === owner { showStoragePicker = true }
    }

    func fetchReviews(_ client: EbbClient) async throws -> [PendingReview] {
        if supportsReviewLifecycle {
            let response: ReviewsResponse = try await client.get("/reviews")
            return response.reviews
        }
        let response: PendingPlans = try await client.get("/plans")
        let external = response.plans.map { PendingReview(plan: $0) }
        // Keep this app's own reviews reachable even on a legacy engine. The
        // new discard endpoint is never attempted without its capability.
        let local = reviews.filter { !$0.approvalOnly && $0.plan.isUnexpired }
        return external + local.filter { saved in !external.contains { $0.id == saved.id } }
    }

    func startReviewRefresh() {
        guard client != nil else { return }
        reviewRefreshTask?.cancel()
        let id = UUID(); reviewRefreshID = id
        reviewRefreshTasks[id] = Task { [weak self] in
            guard let self else { return }
            defer { reviewRefreshTasks[id] = nil }
            await refreshReviews()
        }
    }

    func cancelReviewRefresh() {
        reviewRefreshTask?.cancel()
        reviewRefreshID = UUID(); reviewQueueReadID = UUID()
        reviewQueuePhase = .unloaded
    }

    func rejectPreparedReview(_ plan: Plan) {
        rejectedPreparedReviews = rejectedPreparedReviews.filter { $0.value > Date() }
        rejectedPreparedReviews[plan.id] = plan.expirationDate ?? Date().addingTimeInterval(600)
        reviews.removeAll { $0.id == plan.id }
    }

    func refreshReviews(clearActionError: Bool = false) async {
        guard !Task.isCancelled, let client else { return }
        let request = UUID(); reviewQueueReadID = request
        let previousSelectionReviewID = savedSelectionReview?.review.id
        let previous = reviewQueuePhase
        reviewQueuePhase = .loading(snapshot: previous.hasSnapshot)
        if clearActionError { reviewQueueActionError = nil }
        defer {
            if self.client === client, reviewQueueReadID == request, reviewQueuePhase.isLoading {
                reviewQueuePhase = previous.isLoading ? (previous.hasSnapshot ? .ready : .unloaded) : previous
            }
        }
        do {
            let fetched = try await fetchReviews(client)
            guard !Task.isCancelled, self.client === client, reviewQueueReadID == request else { return }
            var current = fetched.filter { rejectedPreparedReviews[$0.id] == nil }
            // A queue read started before preparation can arrive after the new plan.
            if let added = savedSelectionReview?.review, added.id != previousSelectionReviewID,
               !current.contains(where: { $0.id == added.id }) {
                current.append(added)
            }
            if reviews != current { reviews = current }
            reviewQueuePhase = .ready
        } catch {
            if !Task.isCancelled, self.client === client, reviewQueueReadID == request {
                reviewQueuePhase = .failed(message: error.localizedDescription, snapshot: previous.hasSnapshot)
            }
        }
    }

    var resumableSelectionReview: PendingReview? {
        guard let saved = savedSelectionReview, supportsReviewLifecycle, saved.context.matches(self),
              rejectedPreparedReviews[saved.review.id] == nil, saved.expires > Date() else { return nil }
        return saved.review
    }

    func openReview(_ review: PendingReview, owner: NSWindow? = nil, selectionIsCurrent: (() -> Bool)? = nil) async {
        guard !Task.isCancelled, let client, !working, rejectedPreparedReviews[review.id] == nil,
              owner == nil || reviewQueueOwner === owner else { return }
        func ownsPresentation() -> Bool {
            self.client === client && !Task.isCancelled && (owner == nil || reviewQueueOwner === owner) &&
                selectionIsCurrent?() != false
        }
        busyAction = "Opening review…"
        reviewQueueError = nil
        defer { if self.client === client { busyAction = nil } }
        do {
            let current: PendingReview
            if supportsReviewLifecycle { current = try await client.get("/reviews/\(review.id)") }
            else { current = PendingReview(plan: try await client.get("/plans/\(review.id)")) }
            guard ownsPresentation() else { return }
            guard current.id == review.id, rejectedPreparedReviews[current.id] == nil else { throw PlanReviewError.unavailable }
            if selectionIsCurrent != nil {
                guard resumableSelectionReview?.id == review.id, current == review, !current.plan.approved else {
                    throw PlanReviewError.unavailable
                }
            }
            guard current.canOpen else { throw PlanReviewError.busy }
            guard current.plan.isUnexpired else { throw PlanReviewError.unavailable }
            reviewOnly = current.approvalOnly
            reviewPlan = current.plan
            reviewQueueOwner = nil
        } catch {
            guard ownsPresentation() else { return }
            if selectionIsCurrent != nil {
                switch error {
                case PlanReviewError.unavailable, EbbClientError.http(404, _, _), EbbClientError.http(410, _, _):
                    savedSelectionReview = nil
                    self.error = PlanReviewError.unavailable.localizedDescription
                default:
                    self.error = error.localizedDescription
                }
            } else {
                reviewQueueError = error.localizedDescription
                showReviews = true
            }
            await refreshReviews()
        }
    }

    func discardReview(_ plan: Plan) async throws {
        guard supportsReviewLifecycle else { throw PlanReviewError.unsupported }
        guard !cleaning else { throw PlanReviewError.busy }
        guard let client else { throw URLError(.notConnectedToInternet) }
        let _: EmptyResponse = try await client.post("/plans/\(plan.id)/discard")
        guard self.client === client else { return }
        reviews.removeAll { $0.id == plan.id }
        if reviewPlan?.id == plan.id { reviewPlan = nil }
    }
}
