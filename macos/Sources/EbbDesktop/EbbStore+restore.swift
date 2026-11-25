import EbbCore
import Foundation

extension EbbStore {
    var currentRestoreNotice: RestoreNotice? {
        guard let client, let notice = restoreNotice, notice.client === client else { return nil }
        return notice
    }
    func openRemovedFiles(for result: PlanResult, from client: EbbClient) {
        guard self.client === client else { return }
        operationHistory.showResult(result, client: client)
        pages.loadedSections.remove(.activity)
        if section == .activity {
            Task { [weak self] in
                guard let self, self.client === client, self.section == .activity,
                      self.operationHistory.resultPlanID == result.planId else { return }
                await self.load(force: true)
            }
        } else {
            section = .activity
        }
    }

    func restoreReceipt(_ receipt: OperationReceipt, from client: EbbClient) async {
        guard self.client === client, section == .activity, operationHistory.canRestore(receipt, client: client) else { return }
        await undo(receipt.operation, inHistory: true)
    }

    func undo(_ operation: EbbCore.Operation, inHistory: Bool = false) async {
        guard let client, !working else { return }
        let request = UUID(); restoreRequest = request
        busyAction = "Restoring files…"
        if inHistory { operationHistory.beginRestore(operation) }
        defer {
            if restoreRequest == request {
                restoreRequest = nil
                if busyAction == "Restoring files…" { busyAction = nil }
                if inHistory { operationHistory.cancelRestore(operation, client: client) }
            }
        }
        do {
            let outcome = try await client.restoreOperation(operation)
            guard self.client === client, !Task.isCancelled else { return }
            if inHistory { operationHistory.finishRestore(operation, client: client, result: .success(())) }
            if case .needsAttention(let result) = outcome {
                restoreNotice = RestoreNotice(client: client, result: result)
                showRestoreNotice = false
            }
            invalidateResults()
            await refresh()
        } catch {
            guard self.client === client, !Task.isCancelled else { return }
            if inHistory { operationHistory.finishRestore(operation, client: client, result: .failure(error)) }
            else { self.error = error.localizedDescription }
        }
    }
}
