import EbbCore
import Foundation

extension EbbStore {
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
            let _: EmptyResponse = try await client.post("/ops/\(operation.id)/undo")
            guard self.client === client, !Task.isCancelled else { return }
            invalidateResults()
            await refresh()
        } catch { if self.client === client, !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
