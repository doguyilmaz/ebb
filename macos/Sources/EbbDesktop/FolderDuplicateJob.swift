import EbbCore
import Foundation

@MainActor
final class FolderDuplicateJob {
    let client: any FolderDuplicatesClient
    let request: FolderDuplicatesRequest
    var started = false
    private var released = false
    private var releaseTask: Task<Bool, Never>?

    init(client: any FolderDuplicatesClient, request: FolderDuplicatesRequest) {
        self.client = client; self.request = request
    }

    func release() async -> Bool {
        if released { return true }
        if !started { released = true; return true }
        let task: Task<Bool, Never>
        if let releaseTask { task = releaseTask }
        else {
            task = Task { [client, request] in
                do {
                    let state = try await client.cancelFolderDuplicates(id: request.id)
                    return state.id == request.id && ["cancelled", "expired"].contains(state.state)
                } catch EbbClientError.http(410, _, let code) where code == "folder-search-expired" { return true }
                catch { return false }
            }
            releaseTask = task
        }
        let success = await task.value
        if success { released = true } else { releaseTask = nil }
        return success
    }
}
