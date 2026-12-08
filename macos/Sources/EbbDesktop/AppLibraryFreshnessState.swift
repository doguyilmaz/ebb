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
    private var manual: (id: UUID, task: Task<Void, Never>)?
    private var eligible = true
    private var canRefreshAutomatically: Bool { eligible && manual == nil }

    init(open: @escaping @Sendable ([String]) async throws -> AppLibraryChangeFeed = AppLibraryChangeFeed.native) { self.open = open }
    func retainedDirectoriesChanged() async -> Bool {
        guard let feed, let id = owner else { return false }
        let current = await feed.coversCurrentDirectories()
        return !Task.isCancelled && owns(id) && !current
    }
    func setEligible(_ value: Bool) { eligible = value; readiness?.yield(value) }

    func refreshManually(_ refresh: @escaping @MainActor () async throws -> AppLibraryRefreshOutcome) async {
        guard !Task.isCancelled, manual == nil, !phase.isWorking else { return }
        let id = UUID(), resting = phase
        phase = .refreshing
        let task = Task { [weak self] in
            defer { self?.finishManual(id, resting: resting) }
            guard !Task.isCancelled else { return }
            do {
                let outcome = try await refresh()
                guard !Task.isCancelled, let self, phase == .refreshing else { return }
                switch outcome {
                case .updated: issues = []; phase = feed == nil ? .off : .watching
                case .incomplete(let issues): reportIncomplete(issues)
                case .retired, .deferred: break
                }
            } catch {
                guard !Task.isCancelled, self?.phase == .refreshing else { return }
                self?.reportFailure(error)
            }
        }
        manual = (id, task)
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    func observe(paths: [String], refresh: @escaping @MainActor () async throws -> AppLibraryRefreshOutcome) async {
        let previous = worker, previousManual = manual?.task
        previous?.cancel(); previousManual?.cancel()
        let id = UUID(); owner = id
        feed?.cancel(); feed = nil; readiness?.finish(); readiness = nil
        clearDiagnostics(); phase = .preparing
        let open = open
        let task = Task { [weak self] in
            // A stopped/opening/refreshing predecessor still owns its native
            // resources until it drains. Never open a parallel replacement.
            await previous?.value
            await previousManual?.value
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
                            if self?.canRefreshAutomatically != true || deferred {
                                for await available in availability {
                                    if self?.owns(id) != true || Task.isCancelled || available && self?.canRefreshAutomatically == true { break }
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
                                case .incomplete(let values): self?.reportIncomplete(values)
                                }
                            } catch {
                                guard self?.owns(id) == true, !Task.isCancelled else { break }
                                self?.reportFailure(error)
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
        let previous = worker, previousManual = manual?.task
        owner = nil; readiness?.finish(); readiness = nil
        feed?.cancel(); feed = nil; previous?.cancel(); previousManual?.cancel()
        clearDiagnostics(); phase = .off
        await previous?.value
        await previousManual?.value
    }
    func didReadCatalogue() { if feed != nil, phase != .refreshing { issues = []; phase = .watching } }
    private func finishManual(_ id: UUID, resting: AppLibraryFreshnessPhase) {
        guard manual?.id == id else { return }
        manual = nil
        if phase == .refreshing { phase = resting }
        readiness?.yield(eligible)
    }
    private func reportIncomplete(_ issues: [ApplicationCatalogueIssue]) {
        self.issues = issues
        phase = .needsRefresh("Some locations couldn’t be checked. The previous library is kept.", "Refresh manually to try again.")
    }
    private func reportFailure(_ error: Error) {
        phase = .needsRefresh("The library couldn’t update. Your current list is kept.", Self.details(error))
    }
    private static func details(_ error: Error) -> String {
        let bytes = Array(error.localizedDescription.utf8.prefix(8193))
        return String(decoding: bytes.prefix(8192), as: UTF8.self) + (bytes.count > 8192 ? "\nMessage shortened." : "")
    }
    private func owns(_ id: UUID) -> Bool { owner == id }
    private func clearDiagnostics() { omittedPaths = []; issues = [] }
    private func finish(_ id: UUID, cancelled: Bool) {
        guard owns(id) else { return }
        feed = nil; readiness?.finish(); readiness = nil
        if cancelled { manual?.task.cancel(); clearDiagnostics(); phase = .off }
    }
    deinit { worker?.cancel(); manual?.task.cancel(); feed?.cancel(); readiness?.finish() }
}
