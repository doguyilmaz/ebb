import Combine
import EbbCore
import Foundation

@MainActor
final class RemovedAppsState: ObservableObject {
    @Published private(set) var phase: RemovedAppsPhase = .off
    @Published private(set) var session: ApplicationPresenceSession?
    @Published private(set) var listing: [RemovedAppEntry] = []
    @Published private(set) var appListing = InstalledAppsListing(catalogue: [])
    @Published private(set) var captions: [FilePathKey: String] = [:]
    @Published private(set) var operation: AppPresenceOperation?
    @Published private(set) var unsupportedPaths: [String] = []
    @Published private(set) var waitingForTask = false
    private(set) var listPosition = AppLibraryReadingPosition()
    private(set) var listContext = UUID()
    @Published private(set) var reviewDestination: InstalledAppsState.ReviewDestination?
    @Published var query = "" {
        didSet {
            if query != oldValue {
                listContext = UUID()
                rebuild()
            }
        }
    }
    @Published var selectedID: String? {
        didSet { if helper?.candidateID != selectedID { helper = nil } }
    }
    @Published private(set) var helper: RemovedAppHelper?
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
    private var readinessSequence: UInt64 = 0
    private var startupReadiness: AsyncStream<UInt64>.Continuation?

    init(freshness: AppLibraryFreshnessState? = nil, waitForKeepalive: @escaping @Sendable () async throws -> Void = { try await Task.sleep(nanoseconds: 600_000_000_000) }) {
        self.freshness = freshness ?? AppLibraryFreshnessState(); self.waitForKeepalive = waitForKeepalive
        freshnessChanges = self.freshness.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }
    var selected: RemovedAppEntry? { entries.first { $0.id == selectedID } }
    var selectionOutsideSearch: Bool { selected != nil && !listing.contains { $0.id == selectedID } }
    var count: Int { entries.count }
    var isChecking: Bool { phase == .starting || operation == .refresh }
    var isRequesting: Bool { operation != nil }
    var omittedPaths: [String] { Array(Set(unsupportedPaths + freshness.omittedPaths)).sorted() }
    var automaticChecksNeedAttention: Bool { freshness.phase.needsAttention || !omittedPaths.isEmpty }
    var watchDetails: String? { freshness.phase.details }
    var selection: ApplicationPresenceSelection? {
        guard phase == .watching, let session, session.state == "watching", let expiry = session.expiryDate, expiry > .now,
              let selected, selected.canCheck else { return nil }
        return ApplicationPresenceSelection(session: session.id, candidate: selected.id)
    }

    func earlierApp(at path: String) -> RemovedAppEntry? {
        guard phase == .watching, let expiry = session?.expiryDate, expiry > Date() else { return nil }
        return entries.first { $0.application.path.utf8.elementsEqual(path.utf8) && $0.canCheck }
    }

    func select(_ entry: RemovedAppEntry) {
        reviewDestination = nil
        selectedID = entry.id
    }

    func returnToReviewedApp(_ destination: InstalledAppsState.ReviewDestination) {
        listContext = UUID()
        reviewDestination = destination
        if query.isEmpty { reconcileSelection() } else { query = "" }
    }

    func show(_ helper: RemovedAppHelper) -> Bool {
        guard session?.id == helper.sessionID,
              let entry = earlierApp(at: helper.applicationPath), entry.id == helper.candidateID else { return false }
        listContext = UUID()
        query = ""
        select(entry)
        self.helper = helper
        return true
    }

    func setEligible(_ value: Bool) {
        eligible = value; readinessSequence &+= 1
        freshness.setEligible(value && read == nil)
        startupReadiness?.yield(readinessSequence)
    }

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
        startupReadiness?.finish()
        let (checkpoints, startup) = AsyncStream<UInt64>.makeStream(bufferingPolicy: .bufferingNewest(1))
        startupReadiness = startup
        let job = AppPresenceJob(client: client, paths: paths), token = UUID()
        revision = token; owner = job; clearSnapshot(); phase = .starting
        let source = freshness
        let (lifetime, finish) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        worker = Task { [weak self] in
            defer { startup.finish(); if self?.revision == token { self?.startupReadiness = nil } }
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
            var attempt = job, lastAdmission: UInt64?
            while !Task.isCancelled, self?.owns(attempt, token) == true {
                let current = attempt
                if lastAdmission != nil || self?.eligible != true || self?.canRead() != true {
                    if self?.phase != .waiting { self?.phase = .waiting }
                    var ready = false
                    for await sequence in checkpoints {
                        guard !Task.isCancelled, self?.owns(current, token) == true else { break }
                        if let lastAdmission, sequence <= lastAdmission { continue }
                        guard self?.eligible == true, self?.canRead() == true else { continue }
                        ready = true; break
                    }
                    guard ready else { _ = await current.release(); return }
                }
                if self?.phase != .starting { self?.phase = .starting }
                lastAdmission = self?.readinessSequence
                current.started = true
                var busy = false
                do {
                    let value = try await client.startApplicationPresence(current.request)
                    try Task.checkCancellation()
                    guard self?.owns(current, token) == true else { _ = await current.release(); return }
                    try self?.accept(value, job: current)
                    guard self?.owns(current, token) == true else { _ = await current.release(); return }
                    startup.finish(); self?.startupReadiness = nil
                    self?.startHeartbeat(current, token)
                    let roots = Array(Set(value.locations.filter { $0 != "/" && $0.hasPrefix("/") && $0.utf8.count <= 4096 && !$0.utf8.contains(0) })).sorted()
                    self?.unsupportedPaths = Array(Set(value.locations.filter { !roots.contains($0) })).sorted()
                    source.setEligible(self?.eligible == true)
                    await withTaskCancellationHandler {
                        await source.observe(paths: roots) { [weak self] in
                            guard self?.canRead() == true, self?.eligible == true else { return .deferred }
                            guard let request = self?.begin(.refresh, current, token) else { return .deferred }
                            let result = await request.result()
                            return self?.finish(request, result: result, job: current, token: token) ?? .retired
                        }
                        // An ended native feed retains explicit manual checks.
                        for await _ in lifetime {}
                    } onCancel: { finish.finish() }
                } catch EbbClientError.http(409, _, let code) where code == "operation-busy" {
                    busy = !Task.isCancelled && self?.owns(current, token) == true
                } catch {
                    if !Task.isCancelled, self?.owns(current, token) == true { self?.phase = .failed(Self.details(error)) }
                }
                let released = await current.release()
                guard self?.owns(current, token) == true else { return }
                if busy, released {
                    // Consume only a real checkpoint newer than this admission.
                    // A completion that arrived during the held POST stays in
                    // the one-slot stream; this branch never yields its own retry.
                    attempt = AppPresenceJob(client: client, paths: paths)
                    self?.owner = attempt; self?.clearSnapshot(); self?.phase = .waiting
                    continue
                }
                self?.heartbeat?.cancel(); self?.owner = nil
                if !released { self?.pendingRetirement = current }
                self?.clearSnapshot()
                if case .some(.failed) = self?.phase {} else { self?.phase = released ? .off : .failed("The watch couldn’t be stopped. Retry or reconnect.") }
                return
            }
            _ = await attempt.release()
        }
    }

    @discardableResult
    func cancel() -> Task<Void, Never> {
        let previous = pendingRetirement ?? owner, previousWork = worker, previousRead = read, previousHeartbeat = heartbeat
        previousWork?.cancel(); heartbeat?.cancel(); read?.task.cancel()
        startupReadiness?.finish(); startupReadiness = nil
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
        captions = Dictionary(listing.map { (FilePathKey(path: $0.application.path), $0.candidate.state == "missing" ? "Files to check" : "Location unavailable") }, uniquingKeysWith: { first, _ in first })
        reconcileSelection()
    }

    private func reconcileSelection() {
        if let destination = reviewDestination {
            let entry = earlierApp(at: destination.path)
            let match = entry.flatMap { $0.application.bundleId == destination.bundleId ? $0.id : nil }
            if selectedID != match { selectedID = match }
        } else if selected == nil {
            selectedID = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? listing.first?.id : nil
        }
    }
    private func clearSnapshot() {
        listPosition = AppLibraryReadingPosition()
        listContext = UUID(); reviewDestination = nil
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
    deinit { startupReadiness?.finish(); worker?.cancel(); heartbeat?.cancel(); read?.task.cancel() }
}
