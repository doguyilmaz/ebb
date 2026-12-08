import EbbCore
import Foundation

extension EbbNativeSmoke {
    static func checkReviewLifecycle(client: EbbClient, path: String) async throws {
        let local: Plan = try await client.post("/plans", body: PlanRequest(paths: [path], source: "ui"))
        let external: Plan = try await client.post("/plans", body: PlanRequest(paths: [path], source: "mcp"))
        let before: ReviewsResponse = try await client.get("/reviews")
        try check(before.reviews.contains { $0.id == local.id } && before.reviews.contains { $0.id == external.id }, "A local or external review was hidden")
        let _: Plan = try await client.post("/plans/\(external.id)/approve")
        let approved: PendingReview = try await client.get("/reviews/\(external.id)")
        try check(approved.state == "approved" && approved.plan.approved, "An approved unexecuted review disappeared")
        let _: EmptyResponse = try await client.post("/plans/\(local.id)/discard")
        try check(FileManager.default.fileExists(atPath: path), "Discarding a review changed its file")
        let after: ReviewsResponse = try await client.get("/reviews")
        try check(!after.reviews.contains { $0.id == local.id } && after.reviews.contains { $0.id == external.id }, "Discard changed another client's review")
        do {
            let _: PlanResult = try await client.post("/plans/\(local.id)/execute")
            throw failure("A discarded review was executable")
        } catch EbbClientError.http(let status, _, let code) {
            try check(status == 404 && code == "no-plan", "Discard refusal did not preserve its API error")
        }
        let _: EmptyResponse = try await client.post("/plans/\(external.id)/discard")
        print("ok    saved local/approved reviews, isolated discard and unchanged files")
    }
}
