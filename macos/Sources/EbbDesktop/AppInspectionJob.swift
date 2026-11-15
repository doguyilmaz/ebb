import EbbCore
import Foundation

@MainActor
final class AppInspectionJob {
    let client: any AppInspectionClient
    let request: ApplicationInspectionRequest
    var started = false
    private var released = false
    private var releaseTask: Task<Bool, Never>?

    init(client: any AppInspectionClient, app: ApplicationMetadata, paths: [String]) {
        self.client = client; request = ApplicationInspectionRequest(path: app.path, paths: paths)
    }

    func release() async -> Bool {
        if released { return true }
        if !started { released = true; return true }
        let task: Task<Bool, Never>
        if let releaseTask { task = releaseTask }
        else {
            task = Task { [client, request] in
                do { _ = try await client.cancelApplicationInspection(id: request.id); return true }
                catch { return false }
            }
            releaseTask = task
        }
        let success = await task.value
        if success { released = true }
        else { releaseTask = nil }
        return success
    }
}
