import EbbCore

@MainActor
final class WorkspaceRefreshRequest {
    weak var client: EbbClient?
    var task: Task<Void, Never>?
    var repeatRequested = false
    var includeDuplicates = false
    var completionRevision: UInt64?

    init(client: EbbClient) { self.client = client }
}
