import EbbCore
import Foundation

extension EbbNativeSmoke {
    static func checkFindingReview(client: EbbClient, findings: [FindingView]) async throws {
        guard let finding = findings.first(where: { !$0.ignored && !$0.targets.isEmpty && ["trash", "delete"].contains($0.actions.first?.kind ?? "") }) else {
            throw failure("The cleanup-item fixture is missing")
        }
        let existing = finding.targets.map(\.path).filter { FileManager.default.fileExists(atPath: $0) }
        let plan: Plan = try await client.post("/plans", body: PlanRequest(findingIds: [finding.id], source: "ui"))
        try check(!plan.items.isEmpty && plan.items.allSatisfy { $0.findingId == finding.id }, "A single-item review included another finding")
        try check(!PendingReview(plan: plan).approvalOnly, "A saved app review became client-owned")
        let _: EmptyResponse = try await client.post("/plans/\(plan.id)/discard")
        for path in existing { try check(FileManager.default.fileExists(atPath: path), "Preparing/discarding a review changed a fixture target") }
        print("ok    single cleanup-item review, app ownership and discard preserve recorded targets")
    }
}
