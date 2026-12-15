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
        if section == .apps, appsState.page == .library {
            appRemovalHistoryPlanID = result.planId
        } else if appRemovalHistoryPlanID != result.planId {
            appRemovalHistoryPlanID = nil
        }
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

    func restorePlanReceipts(_ scope: OperationPlanRestore, selecting ids: Set<String>, from client: EbbClient) async {
        guard self.client === client, section == .activity, !working,
              engineCapabilities.contains("reviewed-restore-v1"), operationHistory.canRestorePlan(scope, client: client) else { return }
        let items = scope.selectedReceipts(ids)
        guard !items.isEmpty else { return }
        let request = UUID(); restoreRequest = request
        busyAction = "Restoring files…"
        operationHistory.beginPlanRestore(planID: scope.planID, items: items)
        defer {
            if restoreRequest == request {
                restoreRequest = nil
                if busyAction == "Restoring files…" { busyAction = nil }
            }
        }
        var restoredAny = false
        var stopReason: String?
        restore: for receipt in items {
            guard self.client === client, restoreRequest == request, section == .activity,
                  operationHistory.planRestoreRun?.stopRequested == false, !Task.isCancelled else {
                stopReason = "The restore stopped before every item was tried."
                break restore
            }
            do {
                let outcome = try await client.restoreOperation(receipt.operation, requireReviewedReceipt: true)
                guard self.client === client, restoreRequest == request else {
                    stopReason = "The restore stopped before every item was tried."
                    break restore
                }
                restoredAny = true
                switch outcome {
                case .completed:
                    operationHistory.recordPlanRestore(receipt.operation, result: .restored, client: client)
                case .needsAttention(let result):
                    restoreNotice = RestoreNotice(client: client, result: result)
                    showRestoreNotice = false
                    let message = result.receiptSaved ? "Scan again to refresh space totals." : "The file is back. This session holds its restore record."
                    operationHistory.recordPlanRestore(receipt.operation, result: .restoredWithAttention(message), client: client)
                    if !result.receiptSaved {
                        stopReason = "History couldn’t save a restore record, so ebb stopped."
                        break restore
                    }
                }
            } catch {
                guard self.client === client, restoreRequest == request else {
                    stopReason = "The restore stopped before every item was tried."
                    break restore
                }
                operationHistory.recordPlanRestore(receipt.operation, result: .failed(error.localizedDescription), client: client)
                switch error {
                case EbbClientError.http(400, _, _):
                    continue restore
                case let EbbClientError.http(409, _, code?) where ["scan-running", "searching", "cleaning", "operation-busy"].contains(code):
                    stopReason = "ebb is busy. Try the remaining items when the other task finishes."
                case EbbClientError.http(409, _, "history-changed"):
                    stopReason = "This cleanup changed. Review the latest records before trying again."
                default:
                    stopReason = "ebb stopped after an unexpected error. Review the results in Finder."
                }
                break restore
            }
        }
        operationHistory.finishPlanRestore(client: client, stopReason: stopReason)
        guard restoredAny, self.client === client, restoreRequest == request else { return }
        await appInspection.invalidateFileReports()
        guard self.client === client, restoreRequest == request else { return }
        invalidateResults()
        if !Task.isCancelled { await refresh() }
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
            if inHistory, case .completed = outcome {
                await keepRestoredApplicationSelected(operation, client: client, visit: originatingVisit)
            }
            guard self.client === client, !Task.isCancelled else { return }
            invalidateResults()
            await refresh()
        } catch {
            guard self.client === client, !Task.isCancelled else { return }
            if inHistory { operationHistory.finishRestore(operation, client: client, result: .failure(error)) }
            else { self.error = error.localizedDescription }
        }
    }

    private func keepRestoredApplicationSelected(_ operation: EbbCore.Operation, client: EbbClient, visit: UUID) async {
        guard section == .activity, workspaceVisit == visit, operationHistory.resultPlanID == operation.planId,
              appRemovalHistoryPlanID == operation.planId, appsState.usesLiveCatalogue,
              operation.appContext?.role == "application", let identifier = operation.appContext?.identifier,
              !identifier.isEmpty else { return }
        let locations = appsState.chosenPaths
        let source = appsState.sourceRequest
        guard let catalogue = try? await client.applicationCatalogue(paths: locations), catalogue.complete,
              !Task.isCancelled, self.client === client, section == .activity, workspaceVisit == visit,
              operationHistory.resultPlanID == operation.planId, appRemovalHistoryPlanID == operation.planId,
              appsState.usesLiveCatalogue, appsState.chosenPaths == locations, appsState.sourceRequest == source,
              let app = catalogue.apps.first(where: {
                  $0.path.utf8.elementsEqual(operation.path.utf8) && $0.bundleId == identifier
              }) else { return }
        acceptLiveAppCatalogue(catalogue)
        appsState.selectApp(app.path, revealing: true)
    }
}
