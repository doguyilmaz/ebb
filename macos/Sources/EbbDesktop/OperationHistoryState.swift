import Combine
import EbbCore
import Foundation

@MainActor
final class OperationHistoryState: ObservableObject {
    @Published var operations: [EbbCore.Operation] = [] {
        didSet {
            updateReceipts()
            if resultPlanID != nil, let selectedID, let originalID = groupedRestoreIDs[selectedID] {
                self.selectedID = originalID
                selectionRevealRequest = UUID()
            }
            selectResultReceiptIfLoaded()
        }
    }
    @Published var query = ""
    @Published var filter: OperationHistoryFilter = .all
    @Published var selectedID: String?
    @Published private(set) var phase: OperationHistoryPhase = .idle
    @Published private(set) var nextCursor: String?
    @Published private(set) var source = ""
    @Published private(set) var legacyLimited = false
    @Published private(set) var resultPlanID: String?
    @Published private(set) var selectionRevealRequest: UUID?
    @Published private(set) var restoring: EbbCore.Operation?
    @Published private(set) var restoreFailure: (operation: EbbCore.Operation, message: String)?
    @Published private(set) var planRestoreRun: OperationPlanRestoreRun?
    var position: CGFloat = 0
    var positionContext = ""
    private var request = UUID()
    private var session = UUID()
    private weak var owner: EbbClient?
    private weak var resultClient: EbbClient?
    private var requestedResultOperation: EbbCore.Operation?
    private var fullHistory: (query: String, filter: OperationHistoryFilter, selectedID: String?, position: CGFloat, context: String)?
    private var acknowledgedRestores: [String: EbbCore.Operation] = [:]
    private var cachedPlan: OperationPlanRestore?
    private var receipts: [OperationReceipt] = []
    private var groupedRestoreIDs: [String: String] = [:]
    private var task: Task<Void, Never>?

    private var filtered: (query: String, filter: OperationHistoryFilter, plan: String?, rows: [OperationReceipt])?

    var listing: [OperationReceipt] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if resultPlanID == nil, filter == .all, query.isEmpty { return receipts }
        let filter = filter, resultPlanID = resultPlanID
        if let filtered, filtered.query == query, filtered.filter == filter, filtered.plan == resultPlanID { return filtered.rows }
        let rows = receipts.filter { receipt in
            if let resultPlanID {
                guard receipt.operation.planId == resultPlanID, groupedRestoreIDs[receipt.id] == nil else { return false }
            }
            return filter.includes(receipt) && (query.isEmpty || receipt.matches(query) ||
                (resultPlanID != nil && receipt.restoredAt != nil && "Put back".localizedStandardContains(query)))
        }
        filtered = (query, filter, resultPlanID, rows)
        return rows
    }
    var selection: OperationReceipt? { selectedID.flatMap { id in listing.first { $0.id == id } } }
    var pendingResultOperation: EbbCore.Operation? { selectedID == nil ? requestedResultOperation : nil }
    var contextKey: String { "\(session)|\(source)|\(resultPlanID ?? "")|\(query)|\(filter.rawValue)" }

    @discardableResult
    func showResult(_ result: PlanResult, selecting operation: EbbCore.Operation? = nil, client: EbbClient) -> Bool {
        let target: EbbCore.Operation
        if let operation {
            guard OperationReceipt(operation: operation, restored: false).isSavedResult(for: result.planId),
                  result.ops.contains(operation) else { return false }
            target = operation
        } else {
            guard let preferred = OperationReceipt.preferredResult(in: result) else { return false }
            target = preferred.operation
        }
        use(client)
        cancel()
        if fullHistory == nil { fullHistory = (query, filter, selectedID, position, positionContext) }
        resultClient = client
        resultPlanID = result.planId
        query = ""
        filter = .all
        requestedResultOperation = target
        selectionRevealRequest = UUID()
        selectResultReceiptIfLoaded()
        return true
    }

    func selectReceipt(_ id: String?) {
        requestedResultOperation = nil
        selectionRevealRequest = nil
        selectedID = id
    }

    private func selectResultReceiptIfLoaded() {
        guard let target = requestedResultOperation else { return }
        guard let record = operations.first(where: { $0.id == target.id && $0.planId == target.planId }),
              record.path == target.path, record.action == target.action, record.time == target.time,
              record.result == target.result, record.bytes == target.bytes,
              record.trashUrl == target.trashUrl, record.trashIdentity == target.trashIdentity,
              target.retainedPath == nil || record.retainedPath == target.retainedPath
        else {
            selectedID = nil
            return
        }
        selectedID = groupedRestoreIDs[record.id] ?? record.id
    }

    func showAllHistory() {
        resultClient = nil
        resultPlanID = nil
        requestedResultOperation = nil
        selectionRevealRequest = nil
        guard let fullHistory else { return }
        self.fullHistory = nil
        query = fullHistory.query
        filter = fullHistory.filter
        selectedID = fullHistory.selectedID ?? listing.first?.id
        position = fullHistory.position
        positionContext = fullHistory.context
    }

    func canRestore(_ receipt: OperationReceipt, client: EbbClient) -> Bool {
        owner === client && (resultPlanID == nil || resultClient === client) && !phase.loading && !phase.needsRefresh &&
            receipt.canRestore && selection == receipt
    }

    func planRestore(for planID: String) -> OperationPlanRestore? {
        guard !planID.isEmpty else { return nil }
        let limited = nextCursor != nil || legacyLimited
        if let cachedPlan, cachedPlan.planID == planID, cachedPlan.historyLimited == limited { return cachedPlan }
        let scope = OperationPlanRestore(planID: planID, receipts: receipts, historyLimited: limited)
        cachedPlan = scope.total == 0 ? nil : scope
        return scope.total == 0 ? nil : scope
    }

    func canRestorePlan(_ scope: OperationPlanRestore, client: EbbClient) -> Bool {
        owner === client && (resultPlanID == nil || resultClient === client) && !phase.loading && !phase.needsRefresh &&
            restoring == nil && planRestoreRun?.finished != false && !scope.eligible.isEmpty && planRestore(for: scope.planID) == scope
    }

    func beginPlanRestore(planID: String, items: [OperationReceipt]) {
        planRestoreRun = OperationPlanRestoreRun(planID: planID, items: items)
        restoreFailure = nil
    }

    func recordPlanRestore(_ operation: EbbCore.Operation, result: OperationPlanRestoreRun.ItemResult, client: EbbClient) {
        guard owner === client, planRestoreRun?.record(operation, result) == true else { return }
        if result.putBack { acknowledgedRestores[operation.id] = operation }
    }

    func finishPlanRestore(client: EbbClient, stopReason: String?) {
        guard owner === client, var run = planRestoreRun, !run.finished else { return }
        run.finish(stopReason: stopReason)
        if run.restoredCount > 0 { updateReceipts() }
        planRestoreRun = run
    }

    func requestPlanRestoreStop() {
        if planRestoreRun?.finished == false { planRestoreRun?.stopRequested = true }
    }

    func dismissPlanRestore() {
        if planRestoreRun?.finished == true { planRestoreRun = nil }
    }

    func beginRestore(_ operation: EbbCore.Operation) {
        restoring = operation
        restoreFailure = nil
    }

    func cancelRestore(_ operation: EbbCore.Operation, client: EbbClient) {
        if owner === client, restoring == operation { restoring = nil }
    }

    func finishRestore(_ operation: EbbCore.Operation, client: EbbClient, result: Result<Void, Error>, revealRestored: Bool = false) {
        guard owner === client, restoring == operation else { return }
        restoring = nil
        switch result {
        case .success:
            let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
            // A history refresh can already contain the Undo receipt while the restore request is still finishing.
            let followSelection = revealRestored && filter == .restorable && selectedID == operation.id && receipts.contains {
                $0.operation == operation && (query.isEmpty || $0.matches(query))
            }
            acknowledgedRestores[operation.id] = operation
            updateReceipts()
            if followSelection {
                filter = .restored
                selectionRevealRequest = UUID()
            }
        case .failure(let error):
            restoreFailure = (operation, error.localizedDescription)
        }
    }

    private func updateReceipts() {
        cachedPlan = nil
        filtered = nil
        var undo: [String: EbbCore.Operation] = [:]
        for operation in operations where operation.action == "undo" && operation.result == "done" && operation.id.hasPrefix("undo-") {
            undo[String(operation.id.dropFirst(5))] = operation
        }
        var grouped: [String: String] = [:]
        receipts = operations.map { operation in
            let reversal = undo[operation.id]
            let matched = operation.action == "trash" && reversal?.path == operation.path &&
                reversal?.planId == operation.planId && reversal?.bytes == operation.bytes
            let restored = operation.action == "undo" && operation.result == "done" || matched || acknowledgedRestores[operation.id] == operation
            let receipt = OperationReceipt(operation: operation, restored: restored)
            guard matched, let reversal, !receipt.needsAttention,
                  !OperationReceipt(operation: reversal, restored: true).needsAttention else { return receipt }
            grouped[reversal.id] = operation.id
            return OperationReceipt(operation: operation, restored: restored, restoredAt: reversal.time)
        }
        groupedRestoreIDs = grouped
    }

    private func use(_ client: EbbClient) {
        guard owner !== client else { return }
        cancel()
        showAllHistory()
        owner = client
        session = UUID()
        restoring = nil
        restoreFailure = nil
        planRestoreRun = nil
        acknowledgedRestores.removeAll()
        operations = []
        nextCursor = nil
        source = ""
        legacyLimited = false
        selectedID = nil
        position = 0
        positionContext = ""
    }

    func cancel() {
        task?.cancel(); task = nil; request = UUID()
        if phase.loading { phase = .idle }
    }
    func load(client: EbbClient, paged: Bool, older: Bool = false) async {
        if older { guard !phase.loading, !phase.needsRefresh, owner === client, nextCursor != nil else { return } }
        cancel()
        use(client)
        let request = request
        phase = older ? .loadingOlder : .refreshing
        let task = Task<Void, Never> { [weak self] in
            guard let self else { return }
            await self.fetch(client: client, paged: paged, older: older, request: request)
        }
        self.task = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        if self.request == request { self.task = nil }
    }
    private func fetch(client: EbbClient, paged: Bool, older: Bool, request: UUID) async {
        do {
            if !paged {
                let response: OpsResponse = try await client.get("/ops?limit=500")
                try Task.checkCancellation()
                guard self.request == request, owner === client else { return }
                operations = response.ops; legacyLimited = response.ops.count >= 500; source = "legacy"; nextCursor = nil
            } else {
                let lastLoadedID = older ? nil : operations.last?.id
                let oldSource = source
                var cursor = older ? nextCursor ?? "" : ""
                var receipts: [EbbCore.Operation] = []
                var ids = Set<String>()
                var seenCursors = Set<String>()
                var responseSource = ""
                while true {
                    guard seenCursors.insert(cursor).inserted else { throw EbbClientError.invalidResponse }
                    let page: OperationPageResponse = try await client.get(DiskFormat.query("/ops/page", ["limit": "250", "cursor": cursor]))
                    try Task.checkCancellation()
                    guard self.request == request, owner === client else { return }
                    if !responseSource.isEmpty && responseSource != page.source { throw EbbClientError.invalidResponse }
                    if let next = page.nextCursor, !next.isEmpty, next == cursor { throw EbbClientError.invalidResponse }
                    responseSource = page.source
                    for op in page.ops where ids.insert(op.id).inserted { receipts.append(op) }
                    cursor = page.nextCursor ?? ""
                    if older || cursor.isEmpty || oldSource != page.source || (lastLoadedID.map { ids.contains($0) } ?? true) { break }
                }
                if older {
                    guard responseSource == source else { throw EbbClientError.http(status: 409, message: "History changed. Refresh it to continue.", code: "history-changed") }
                    let previousIDs = Set(operations.map(\.id))
                    operations += receipts.filter { !previousIDs.contains($0.id) }
                } else { operations = receipts }
                nextCursor = cursor.isEmpty ? nil : cursor; source = responseSource; legacyLimited = false
            }
            if requestedResultOperation == nil, !operations.contains(where: { $0.id == selectedID }) {
                selectedID = listing.first?.id
            }
            phase = .idle
        } catch {
            guard self.request == request, owner === client else { return }
            if Task.isCancelled || error is CancellationError { phase = .idle; return }
            let changed: Bool
            if case EbbClientError.http(status: 409, message: _, code: _) = error { changed = true } else { changed = false }
            phase = .failed(error.localizedDescription, needsRefresh: changed || !older)
        }
    }
}
