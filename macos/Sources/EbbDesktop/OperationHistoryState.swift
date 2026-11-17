import Combine
import EbbCore
import Foundation

@MainActor
final class OperationHistoryState: ObservableObject {
    @Published var operations: [EbbCore.Operation] = []
    @Published var query = ""
    @Published var filter: OperationHistoryFilter = .all
    @Published var selectedID: String?
    @Published private(set) var phase: OperationHistoryPhase = .idle
    @Published private(set) var nextCursor: String?
    @Published private(set) var source = ""
    @Published private(set) var legacyLimited = false
    var position: CGFloat = 0
    var positionContext = ""
    private var request = UUID()
    private var session = UUID()
    private weak var owner: EbbClient?
    private var task: Task<Void, Never>?

    var listing: [OperationReceipt] {
        let restored = Set(operations.filter { $0.action == "undo" && $0.result == "done" && $0.id.hasPrefix("undo-") }.map { String($0.id.dropFirst(5)) })
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return operations.map { OperationReceipt(operation: $0, restored: ($0.action == "undo" && $0.result == "done") || restored.contains($0.id)) }.filter {
            filter.includes($0) && (query.isEmpty || $0.operation.path.localizedStandardContains(query) || $0.name.localizedStandardContains(query) || $0.appSummary?.localizedStandardContains(query) == true || $0.actionTitle.localizedStandardContains(query))
        }
    }
    var selection: OperationReceipt? { listing.first { $0.id == selectedID } }
    var contextKey: String { "\(session)|\(source)|\(query)|\(filter.rawValue)" }

    func cancel() {
        task?.cancel(); task = nil; request = UUID()
        if phase.loading { phase = .idle }
    }
    func load(client: EbbClient, paged: Bool, older: Bool = false) async {
        if older { guard !phase.loading, !phase.needsRefresh, owner === client, nextCursor != nil else { return } }
        cancel()
        if owner !== client { session = UUID(); operations = []; nextCursor = nil; source = ""; selectedID = nil; position = 0; positionContext = "" }
        owner = client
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
            if !operations.contains(where: { $0.id == selectedID }) { selectedID = operations.first?.id }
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
