import EbbCore
import Foundation

struct AppPresenceRead: Sendable {
    let id = UUID()
    let operation: AppPresenceOperation
    let task: Task<ApplicationPresenceSession, Error>

    func result() async -> Result<ApplicationPresenceSession, Error> {
        await withTaskCancellationHandler { await task.result } onCancel: { task.cancel() }
    }
}
