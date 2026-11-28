import EbbCore
import Foundation

extension EbbStore {
    var currentRestoreNotice: RestoreNotice? {
        guard let client, let notice = restoreNotice, notice.client === client else { return nil }
        return notice
    }
    @discardableResult
    func openCleanupHistory(for result: PlanResult, selecting operation: EbbCore.Operation? = nil, from client: EbbClient) -> Bool {
        guard self.client === client, operationHistory.showResult(result, selecting: operation, client: client) else { return false }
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
        return true
    }

    func restoreReceipt(_ receipt: OperationReceipt, from client: EbbClient) async {
        guard self.client === client, section == .activity, operationHistory.canRestore(receipt, client: client) else { return }
        await undo(receipt.operation, inHistory: true)
    }

    func undo(_ operation: EbbCore.Operation, inHistory: Bool = false) async {
        guard let client, !working else { return }
        let request = UUID(); restoreRequest = request
        let originatingVisit = workspaceVisit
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
            if inHistory {
                operationHistory.finishRestore(operation, client: client, result: .success(()),
                                               revealRestored: section == .activity && workspaceVisit == originatingVisit)
            }
            if case .needsAttention(let result) = outcome {
                restoreNotice = RestoreNotice(client: client, result: result)
                showRestoreNotice = false
            }
            await appInspection.invalidateFileReports()
            guard self.client === client, !Task.isCancelled else { return }
            invalidateResults()
            await refresh()
        } catch {
            guard self.client === client, !Task.isCancelled else { return }
            if inHistory { operationHistory.finishRestore(operation, client: client, result: .failure(error)) }
            else { self.error = error.localizedDescription }
        }
    }
}
