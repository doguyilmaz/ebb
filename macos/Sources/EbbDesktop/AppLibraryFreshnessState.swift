import EbbCore
import EbbRuntime
import SwiftUI

@MainActor
final class AppLibraryFreshnessState: ObservableObject {
    @Published private(set) var phase: AppLibraryFreshnessPhase = .off
    @Published private(set) var omittedPaths: [String] = []
    @Published private(set) var issues: [ApplicationCatalogueIssue] = []
    private let open: @Sendable ([String]) async throws -> AppLibraryChangeFeed
    private var owner: UUID?
    private var feed: AppLibraryChangeFeed?
    private var readiness: AsyncStream<Bool>.Continuation?
    private var worker: Task<Void, Never>?
    private var eligible = true

    init(open: @escaping @Sendable ([String]) async throws -> AppLibraryChangeFeed = AppLibraryChangeFeed.native) { self.open = open }
    func setEligible(_ value: Bool) { eligible = value; readiness?.yield(value) }
    func observe(paths: [String], refresh: @escaping @MainActor () async throws -> AppLibraryRefreshOutcome) async {
        let previous = worker
        previous?.cancel()
        let id = UUID(); owner = id
        feed?.cancel(); feed = nil; readiness?.finish(); readiness = nil
        clearDiagnostics(); phase = .preparing
        let open = open
        let task = Task { [weak self] in
            // A stopped/opening/refreshing predecessor still owns its native
            // resources until it drains. Never open a parallel replacement.
            await previous?.value
            guard self?.owns(id) == true, !Task.isCancelled else { self?.finish(id, cancelled: true); return }
            let (availability, ready) = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))
            self?.readiness = ready
            do {
                let source = try await open(paths)
                guard self?.owns(id) == true, !Task.isCancelled else {
                    await source.stop(); self?.finish(id, cancelled: Task.isCancelled); return
                }
                self?.feed = source; self?.omittedPaths = source.omittedPaths; self?.issues = []; self?.phase = .watching
                await withTaskCancellationHandler {
                    for await _ in source.changes {
                        var pending = true, deferred = false
                        while pending && self?.owns(id) == true && !Task.isCancelled {
                            if self?.eligible != true || deferred {
                                for await available in availability {
                                    if self?.owns(id) != true || Task.isCancelled || available && self?.eligible == true { break }
                                }
                            }
                            guard self?.owns(id) == true, !Task.isCancelled else { break }
                            pending = false; self?.phase = .refreshing
                            do {
                                let outcome = try await refresh()
                                guard self?.owns(id) == true, !Task.isCancelled else { break }
                                switch outcome {
                                case .updated: self?.issues = []; self?.phase = .watching
                                case .retired: self?.phase = .watching
                                case .deferred: deferred = true; pending = true; self?.phase = .watching
                                case .incomplete(let values):
                                    self?.issues = values
                                    self?.phase = .needsRefresh("Some locations couldn’t be checked. The previous library is kept.", "Refresh manually to try again.")
                                }
                            } catch {
                                guard self?.owns(id) == true, !Task.isCancelled else { break }
                                self?.phase = .needsRefresh("The library couldn’t update. Your current list is kept.", Self.details(error))
                            }
                        }
                    }
                } onCancel: { source.cancel() }
                await source.stop()
                if self?.owns(id) == true, !Task.isCancelled { self?.phase = .needsRefresh("Automatic refresh stopped.", "Refresh the library manually.") }
            } catch {
                if self?.owns(id) == true, !Task.isCancelled { self?.phase = .needsRefresh("Automatic refresh is unavailable.", Self.details(error)) }
            }
            self?.finish(id, cancelled: Task.isCancelled)
        }
        worker = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }
    func stop() async {
        let previous = worker
        owner = nil; readiness?.finish(); readiness = nil
        feed?.cancel(); feed = nil; previous?.cancel()
        clearDiagnostics(); phase = .off
        await previous?.value
    }
    func didReadCatalogue() { if feed != nil { issues = []; phase = .watching } }
    private static func details(_ error: Error) -> String {
        let bytes = Array(error.localizedDescription.utf8.prefix(8193))
        return String(decoding: bytes.prefix(8192), as: UTF8.self) + (bytes.count > 8192 ? "\nMessage shortened." : "")
    }
    private func owns(_ id: UUID) -> Bool { owner == id }
    private func clearDiagnostics() { omittedPaths = []; issues = [] }
    private func finish(_ id: UUID, cancelled: Bool) {
        guard owns(id) else { return }
        feed = nil; readiness?.finish(); readiness = nil
        if cancelled { clearDiagnostics(); phase = .off }
    }
    deinit { worker?.cancel(); feed?.cancel(); readiness?.finish() }
}
