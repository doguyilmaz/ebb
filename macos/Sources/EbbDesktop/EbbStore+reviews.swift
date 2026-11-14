import EbbCore
import AppKit

extension EbbStore {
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

    func refreshReviews() async {
        guard let client else { return }
        do {
            let current = try await fetchReviews(client)
            guard !Task.isCancelled, self.client === client else { return }
            if reviews != current { reviews = current }
        } catch { if !Task.isCancelled, self.client === client { reviewQueueError = error.localizedDescription } }
    }

    func openReview(_ review: PendingReview, owner: NSWindow? = nil) async {
        guard !Task.isCancelled, let client, !working, owner == nil || reviewQueueOwner === owner else { return }
        busyAction = "Opening review…"
        reviewQueueError = nil
        defer { if self.client === client { busyAction = nil } }
        do {
            let current: PendingReview
            if supportsReviewLifecycle { current = try await client.get("/reviews/\(review.id)") }
            else { current = PendingReview(plan: try await client.get("/plans/\(review.id)")) }
            guard !Task.isCancelled, self.client === client, owner == nil || reviewQueueOwner === owner else { return }
            guard current.canOpen else { throw PlanReviewError.busy }
            guard current.plan.isUnexpired else { throw PlanReviewError.unavailable }
            reviewOnly = current.approvalOnly
            reviewPlan = current.plan
            reviewQueueOwner = nil
        } catch {
            if !Task.isCancelled, self.client === client, owner == nil || reviewQueueOwner === owner {
                reviewQueueError = error.localizedDescription
                showReviews = true
                await refreshReviews()
            }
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
