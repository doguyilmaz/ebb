public struct PendingReview: Codable, Sendable, Equatable, Identifiable {
    public let plan: Plan
    public let state: String
    public var id: String { plan.id }
    public var canOpen: Bool { state == "review" || state == "approved" }

    // Source selects presentation, never authorization. The engine still
    // requires explicit approval and rechecks every item before execution.
    public var approvalOnly: Bool { !["ui", "native-apps", "native-app-reset", "native-left-behind"].contains(plan.source) }

    public init(plan: Plan, state: String = "review") { self.plan = plan; self.state = state }
}
