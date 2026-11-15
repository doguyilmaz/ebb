import Combine
import EbbCore
import Foundation

@MainActor
final class RemovedAppsState: ObservableObject {
    @Published private(set) var phase: RemovedAppsPhase = .off
    @Published private(set) var session: ApplicationPresenceSession?
    @Published private(set) var listing: [RemovedAppEntry] = []
    @Published private(set) var appListing = InstalledAppsListing(catalogue: [])
    @Published private(set) var captions: [String: String] = [:]
    @Published private(set) var operation: AppPresenceOperation?
    @Published private(set) var unsupportedPaths: [String] = []
    @Published private(set) var waitingForTask = false
    @Published var query = "" { didSet { if query != oldValue { rebuild() } } }
    @Published var selectedID: String?
    var canRead: () -> Bool = { true }
    var changed: (ApplicationPresenceSession?) -> Void = { _ in }
    private let freshness: AppLibraryFreshnessState
    private let waitForKeepalive: @Sendable () async throws -> Void
    private var freshnessChanges: AnyCancellable?
    private var owner: AppPresenceJob?
    private var pendingRetirement: AppPresenceJob?
    private var worker: Task<Void, Never>?
    private var heartbeat: Task<Void, Never>?
    private var read: AppPresenceRead?
    private var revision = UUID()
    private var entries: [RemovedAppEntry] = []
    private var eligible = true

    init(freshness: AppLibraryFreshnessState? = nil, waitForKeepalive: @escaping @Sendable () async throws -> Void = { try await Task.sleep(nanoseconds: 600_000_000_000) }) {
        self.freshness = freshness ?? AppLibraryFreshnessState(); self.waitForKeepalive = waitForKeepalive
        freshnessChanges = self.freshness.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }
    var selected: RemovedAppEntry? { listing.first { $0.id == selectedID } }
    var count: Int { entries.count }
    var isChecking: Bool { phase == .starting || operation == .refresh }
    var isRequesting: Bool { operation != nil }
    var omittedPaths: [String] { Array(Set(unsupportedPaths + freshness.omittedPaths)).sorted() }
    var automaticChecksNeedAttention: Bool { freshness.phase.needsAttention || !omittedPaths.isEmpty }
    var watchDetails: String? { freshness.phase.details }
    var selection: ApplicationPresenceSelection? {
        guard phase == .watching, let session, let selected, selected.canCheck else { return nil }
        return ApplicationPresenceSelection(session: session.id, candidate: selected.id)
    }

    func setEligible(_ value: Bool) { eligible = value; freshness.setEligible(value && read == nil) }

    // Foreground intake first owns the readiness gate, then awaits the current
    // publication. Cancelling this waiter leaves the observation read owned here.
    func waitForCurrentRead() async throws {
        try Task.checkCancellation()
        if read == nil { return }
        for await value in $operation.values {
            try Task.checkCancellation()
            if value == nil { return }
        }
        try Task.checkCancellation()
    }

    func start(client: any AppPresenceClient, paths: [String]) {
        let previous = pendingRetirement ?? owner, previousWork = worker, previousRead = read, previousHeartbeat = heartbeat
        previousWork?.cancel(); heartbeat?.cancel(); read?.task.cancel()
        let job = AppPresenceJob(client: client, paths: paths), token = UUID()
        revision = token; owner = job; clearSnapshot(); phase = .starting
        let source = freshness
        let (lifetime, finish) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        worker = Task { [weak self] in
            let previousReleased = await previous?.release() ?? true
            if let previousRead { _ = await previousRead.task.result }
            await previousWork?.value
            await previousHeartbeat?.value
            await source.stop()
            guard !Task.isCancelled, self?.owns(job, token) == true else { _ = await job.release(); return }
            if let previous, !previousReleased, previous.client === client {
                self?.pendingRetirement = previous
                self?.phase = .failed("The previous watch couldn’t be stopped. Retry or reconnect.")
                return
            }
            self?.pendingRetirement = nil
            job.started = true
            do {
                let value = try await client.startApplicationPresence(job.request)
                try Task.checkCancellation()
                guard self?.owns(job, token) == true else { _ = await job.release(); return }
                try self?.accept(value, job: job)
                self?.startHeartbeat(job, token)
                let paths = Array(Set(value.locations.filter { $0 != "/" && $0.hasPrefix("/") && $0.utf8.count <= 4096 && !$0.utf8.contains(0) })).sorted()
                self?.unsupportedPaths = Array(Set(value.locations.filter { !paths.contains($0) })).sorted()
                source.setEligible(self?.eligible == true)
                await withTaskCancellationHandler {
                    await source.observe(paths: paths) { [weak self] in
                        guard self?.canRead() == true, self?.eligible == true else { return .deferred }
                        guard let request = self?.begin(.refresh, job, token) else { return .deferred }
                        let result = await request.result()
                        return self?.finish(request, result: result, job: job, token: token) ?? .retired
                    }
                    // A failed/ended native feed leaves an explicit manual-check
                    // mode. The session remains owned until stop/deallocation.
                    for await _ in lifetime {}
                } onCancel: { finish.finish() }
            } catch {
                if !Task.isCancelled, self?.owns(job, token) == true { self?.phase = .failed(Self.details(error)) }
            }
            let released = await job.release()
            guard self?.owns(job, token) == true else { return }
            self?.heartbeat?.cancel(); self?.owner = nil
            if !released { self?.pendingRetirement = job }
            self?.clearSnapshot()
            if case .some(.failed) = self?.phase {} else { self?.phase = released ? .off : .failed("The watch couldn’t be stopped. Retry or reconnect.") }
        }
    }

    @discardableResult
    func cancel() -> Task<Void, Never> {
        let previous = pendingRetirement ?? owner, previousWork = worker, previousRead = read, previousHeartbeat = heartbeat
        previousWork?.cancel(); heartbeat?.cancel(); read?.task.cancel()
        let token = UUID(); revision = token
        phase = .stopping; clearSnapshot()
        let source = freshness
        let retirement = Task { [weak self] in
            let released = await previous?.release() ?? true
            if let previousRead { _ = await previousRead.task.result }
            await previousWork?.value; await previousHeartbeat?.value; await source.stop()
            guard self?.revision == token else { return }
            self?.pendingRetirement = released ? nil : previous
            self?.owner = nil; self?.worker = nil
            self?.phase = released ? .off : .failed("The watch couldn’t be stopped. Retry or reconnect.")
        }
        worker = retirement
        return retirement
    }
    func stop() async { await cancel().value }

    @discardableResult
    func refresh() -> Task<Void, Never> { manual(.refresh) }
    @discardableResult
    func dismiss(_ id: String) -> Task<Void, Never> { manual(.dismiss(id)) }

    private func manual(_ operation: AppPresenceOperation) -> Task<Void, Never> {
        guard canRead(), eligible, let owner, phase.isEnabled else { return Task {} }
        let token = revision
        guard let request = begin(operation, owner, token) else { return Task {} }
        return Task { [weak self] in
            let result = await request.result()
            _ = self?.finish(request, result: result, job: owner, token: token)
        }
    }

    private func begin(_ operation: AppPresenceOperation, _ job: AppPresenceJob, _ token: UUID) -> AppPresenceRead? {
        guard owns(job, token), phase.isEnabled, read == nil else { return nil }
        let client = job.client, id = job.request.id
        let task = Task {
            switch operation {
            case .refresh: try await client.refreshApplicationPresence(id: id)
            case .keepAlive: try await client.keepApplicationPresenceAlive(id: id)
            case .dismiss(let candidate): try await client.dismissApplicationPresence(id: id, candidate: candidate)
            }
        }
        let value = AppPresenceRead(operation: operation, task: task)
        if operation == .refresh { waitingForTask = false }
        read = value; self.operation = operation; freshness.setEligible(false)
        return value
    }

    private func finish(_ request: AppPresenceRead, result: Result<ApplicationPresenceSession, Error>, job: AppPresenceJob, token: UUID) -> AppLibraryRefreshOutcome {
        guard owns(job, token), read?.id == request.id else { return .retired }
        read = nil; operation = nil
        do {
            let value = try result.get()
            try accept(value, job: job)
            freshness.setEligible(eligible)
            return value.state == "watching" ? .updated : .incomplete(value.issues)
        } catch is CancellationError { freshness.setEligible(eligible); return .retired }
        catch EbbClientError.http(409, _, let code) where code == "operation-busy" {
            waitingForTask = true
            // Wait for the next store/helper readiness checkpoint; yielding our
            // own true here would make the coalescer retry a busy helper forever.
            freshness.setEligible(false)
            return .deferred
        }
        catch EbbClientError.http(let status, _, let code) where status == 410 || code == "app-observation-changed" {
            phase = .failed("This watch ended. Start a new watch to check future changes.")
            clearSnapshot(); worker?.cancel(); heartbeat?.cancel(); return .retired
        } catch {
            freshness.setEligible(eligible)
            phase = .needsRefresh(Self.details(error)); changed(nil)
            return .incomplete([])
        }
    }

    private func accept(_ value: ApplicationPresenceSession, job: AppPresenceJob) throws {
        let parsed = value.candidates.compactMap(RemovedAppEntry.init)
        guard value.id == job.request.id, ["starting", "refreshing", "watching", "needs-refresh"].contains(value.state),
              let expiry = value.expiryDate, expiry > Date(), value.locations.count <= 128, value.issues.count <= 128,
              value.candidates.count <= 128, parsed.count == value.candidates.count,
              Set(parsed.map(\.id)).count == parsed.count,
              Set(parsed.map { $0.application.path }).count == parsed.count else { throw EbbClientError.invalidResponse }
        session = value; entries = parsed.filter { $0.expires > Date() }.sorted { $0.detected > $1.detected }
        phase = value.state == "watching" ? .watching : .needsRefresh(String((value.error ?? "Some app locations need another check.").prefix(8192)))
        rebuild(); changed(value)
    }
    private func rebuild() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        listing = entries.filter { text.isEmpty || [$0.application.name, $0.application.bundleId, $0.application.path].contains { $0.localizedCaseInsensitiveContains(text) } }
        let metadata = listing.map(\.application)
        if appListing.entries != metadata.map(ApplicationLibraryEntry.live) { appListing = InstalledAppsListing(catalogue: metadata) }
        captions = Dictionary(listing.map { ($0.application.path, $0.candidate.state == "missing" ? "Files to check" : "Location unavailable") }, uniquingKeysWith: { first, _ in first })
        if !listing.contains(where: { $0.id == selectedID }) { selectedID = listing.first?.id }
    }
    private func clearSnapshot() {
        read = nil; operation = nil; session = nil; entries = []; listing = []; appListing = InstalledAppsListing(catalogue: []); captions = [:]; selectedID = nil; unsupportedPaths = []; waitingForTask = false
        changed(nil)
    }
    private func owns(_ job: AppPresenceJob, _ token: UUID) -> Bool { owner === job && revision == token }
    private func startHeartbeat(_ job: AppPresenceJob, _ token: UUID) {
        let wait = waitForKeepalive
        heartbeat?.cancel()
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                do { try await wait() } catch { break }
                guard !Task.isCancelled, self?.owns(job, token) == true else { break }
                guard let request = self?.begin(.keepAlive, job, token) else { continue }
                let result = await request.result()
                _ = self?.finish(request, result: result, job: job, token: token)
            }
        }
    }
    private static func details(_ error: Error) -> String {
        String(decoding: error.localizedDescription.utf8.prefix(8192), as: UTF8.self)
    }
    deinit { worker?.cancel(); heartbeat?.cancel(); read?.task.cancel() }
}
