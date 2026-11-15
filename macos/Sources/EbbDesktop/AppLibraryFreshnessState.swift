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
    private var eligible = true

    init(open: @escaping @Sendable ([String]) async throws -> AppLibraryChangeFeed = AppLibraryChangeFeed.native) { self.open = open }
    func setEligible(_ value: Bool) { eligible = value; readiness?.yield(value) }
    func observe(paths: [String], refresh: @escaping @MainActor () async throws -> AppLibraryRefreshOutcome) async {
        let id = UUID(); owner = id
        let old = feed; feed = nil; old?.cancel(); readiness?.finish(); readiness = nil
        await old?.stop()
        guard owner == id, !Task.isCancelled else { return }
        let (availability, ready) = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))
        readiness = ready
        do {
            let source = try await open(paths)
            guard owner == id, !Task.isCancelled else { await source.stop(); return }
            feed = source; omittedPaths = source.omittedPaths; issues = []; phase = .watching
            await withTaskCancellationHandler {
                for await _ in source.changes {
                    var pending = true, deferred = false
                    while pending && owner == id && !Task.isCancelled {
                        if !eligible || deferred {
                            for await ready in availability {
                                if owner != id || Task.isCancelled || ready && eligible { break }
                            }
                        }
                        guard owner == id, !Task.isCancelled else { break }
                        pending = false; phase = .refreshing
                        do {
                            let outcome = try await refresh()
                            guard owner == id, !Task.isCancelled else { break }
                            switch outcome {
                            case .updated: issues = []; phase = .watching
                            case .retired: phase = .watching
                            case .deferred: deferred = true; pending = true; phase = .watching
                            case .incomplete(let values):
                                issues = values
                                phase = .needsRefresh("Some locations couldn’t be checked. The previous library is kept.", "Refresh manually to try again.")
                            }
                        } catch {
                            guard owner == id, !Task.isCancelled else { break }
                            phase = .needsRefresh("The library couldn’t update. Your current list is kept.", Self.details(error))
                        }
                    }
                }
            } onCancel: { source.cancel() }
            await source.stop()
            if owner == id, !Task.isCancelled { phase = .needsRefresh("Automatic refresh stopped.", "Refresh the library manually.") }
        } catch { if owner == id, !Task.isCancelled { phase = .needsRefresh("Automatic refresh is unavailable.", Self.details(error)) } }
        guard owner == id else { return }
        feed = nil; readiness?.finish(); readiness = nil
        if Task.isCancelled { phase = .off }
    }
    func stop() async {
        owner = nil; readiness?.finish(); readiness = nil
        let source = feed; feed = nil; source?.cancel(); await source?.stop(); phase = .off
    }
    func didReadCatalogue() { if feed != nil { issues = []; phase = .watching } }
    private static func details(_ error: Error) -> String {
        let bytes = Array(error.localizedDescription.utf8.prefix(8193))
        return String(decoding: bytes.prefix(8192), as: UTF8.self) + (bytes.count > 8192 ? "\nMessage shortened." : "")
    }
    deinit { feed?.cancel(); readiness?.finish() }
}
