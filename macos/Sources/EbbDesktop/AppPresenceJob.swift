import EbbCore
import Foundation

@MainActor
final class AppPresenceJob {
    let client: any AppPresenceClient
    let request: ApplicationPresenceRequest
    var started = false
    private var released = false
    private var releaseTask: Task<Bool, Never>?

    init(client: any AppPresenceClient, paths: [String]) {
        self.client = client; request = ApplicationPresenceRequest(paths: paths)
    }
    func release() async -> Bool {
        if released { return true }
        if !started { released = true; return true }
        let task: Task<Bool, Never>
        if let releaseTask { task = releaseTask }
        else {
            task = Task { [client, request] in
                do { try await client.stopApplicationPresence(id: request.id); return true }
                catch EbbClientError.http(410, _, let code) where code == "app-observation-expired" { return true }
                catch { return false }
            }
            releaseTask = task
        }
        let success = await task.value
        if success { released = true } else { releaseTask = nil }
        return success
    }
}
