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
