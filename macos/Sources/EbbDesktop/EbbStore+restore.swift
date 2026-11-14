import EbbCore
import Foundation

extension EbbStore {
    var currentRestoreNotice: RestoreNotice? {
        guard let client, let notice = restoreNotice, notice.client === client else { return nil }
        return notice
    }
    func undo(_ operation: EbbCore.Operation) async {
        guard let client, !working else { return }
        let request = UUID(); restoreRequest = request
        busyAction = "Restoring files…"
        defer {
            if restoreRequest == request {
                restoreRequest = nil
                if busyAction == "Restoring files…" { busyAction = nil }
            }
        }
        do {
            let outcome = try await client.restoreOperation(operation)
            guard self.client === client, !Task.isCancelled else { return }
            if case .needsAttention(let result) = outcome {
                restoreNotice = RestoreNotice(client: client, result: result)
                showRestoreNotice = false
            }
            invalidateResults()
            await refresh()
        } catch { if self.client === client, !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
