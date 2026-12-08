import Combine
import EbbCore
import Foundation

@MainActor
final class FolderDuplicateSearch: ObservableObject {
    @Published private(set) var phase: FolderDuplicatePhase = .idle
    private var job: FolderDuplicateJob?
    private var pendingRetirement: FolderDuplicateJob?
    private var worker: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private var revision = UUID()
    private var reviewIDs: Set<String> = []

    var isBusy: Bool { phase.isBusy }

    @discardableResult
    func search(_ request: FolderDuplicatesRequest, client: any FolderDuplicatesClient) -> Task<Void, Never> {
        let previous = pendingRetirement ?? job, previousWork = worker
        let display = phase.displayed.flatMap { FilePathKey.matches($0.result.root, request.path) ? $0 : nil }
        previousWork?.cancel(); expiry?.cancel()
        let token = UUID(), next = FolderDuplicateJob(client: client, request: request)
        // A queued replacement must not overwrite the owner still being retired.
        // Another search/cancel can arrive while DELETE is awaiting its response.
        revision = token; reviewIDs.removeAll(); phase = .searching(request, snapshot: nil, previous: display)
        let task = Task { [weak self] in
            let released = await previous?.release() ?? true
            await previousWork?.value
            guard self?.revision == token, !Task.isCancelled else { return }
            if !released, let previous, previous.client === client {
                self?.pendingRetirement = previous
                self?.phase = .failed(display, "The previous search couldn’t be stopped. Try again or reconnect.")
                return
            }
            self?.pendingRetirement = nil
            do {
                self?.job = next
                next.started = true
                var state = try await client.startFolderDuplicates(request)
                while true {
                    try Task.checkCancellation()
                    guard self?.revision == token else { _ = await next.release(); return }
                    guard state.id == request.id, FilePathKey.matches(state.path, request.path) else { throw EbbClientError.invalidResponse }
                    if state.state == "ready" {
                        guard let ready = FolderDuplicateReady(state, request: request) else { throw EbbClientError.invalidResponse }
                        self?.accept(ready, token: token)
                        return
                    }
                    if state.state == "cancelled" {
                        self?.phase = .stopped(display)
                        return
                    }
                    guard state.state == "running" || state.state == "cancelling" else {
                        throw EbbClientError.http(status: 409, message: state.error ?? "This search is no longer available. Search the folder again.",
                                                  code: state.errorCode ?? "folder-search-unavailable")
                    }
                    self?.phase = .searching(request, snapshot: state, previous: display)
                    // This endpoint has no shared progress events. Poll only this
                    // owned job while it runs; no idle or completed-result loop.
                    try await Task.sleep(nanoseconds: 350_000_000)
                    state = try await client.folderDuplicates(id: request.id)
                }
            } catch {
                let cancelled = Task.isCancelled
                let released = await next.release()
                guard self?.revision == token else { return }
                if !released { self?.pendingRetirement = next }
                if cancelled {
                    self?.phase = .stopped(display)
                } else if case EbbClientError.http(_, _, "folder-location-mounted-root") = error {
                    self?.phase = .needsSubfolder(request.path, previous: display)
                } else {
                    self?.phase = .failed(display, error.localizedDescription)
                }
            }
        }
        worker = task
        return task
    }

    @discardableResult
    func cancel(clear: Bool = false) -> Task<Void, Never> {
        let request = pendingRetirement ?? job, previousWork = worker
        let display = clear ? nil : phase.displayed
        previousWork?.cancel(); expiry?.cancel()
        let token = UUID(); revision = token
        reviewIDs.removeAll()
        phase = request == nil ? .idle : .cancelling(display)
        let task = Task { [weak self] in
            let released = await request?.release() ?? true
            await previousWork?.value
            guard self?.revision == token else { return }
            self?.pendingRetirement = released ? nil : request
            self?.job = nil
            self?.phase = released ? (clear ? .idle : .stopped(display)) : .failed(display, "The search couldn’t be stopped. Reconnect to check its status.")
        }
        worker = task
        return task
    }

    func stop() async { await cancel(clear: true).value }

    func invalidate(id: String? = nil) {
        guard case .ready(let ready) = phase, id == nil || ready.id == id else { return }
        expiry?.cancel(); phase = .expired(ready)
    }

    func recordReview(_ reviewID: String, searchID: String) {
        guard phase.ready?.id == searchID else { return }
        reviewIDs.insert(reviewID)
    }

    func invalidate(reviewID: String) {
        if reviewIDs.contains(reviewID) { invalidate() }
    }

    func owns(id: String, resultTime: String) -> Bool {
        phase.ready.map { $0.id == id && $0.result.time == resultTime } ?? false
    }

    private func accept(_ ready: FolderDuplicateReady, token: UUID) {
        phase = .ready(ready)
        expiry = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(min(86_400, max(0, ready.expires.timeIntervalSinceNow)) * 1_000_000_000)) }
            catch { return }
            guard self?.revision == token else { return }
            self?.phase = .expired(ready)
        }
    }

    deinit { worker?.cancel(); expiry?.cancel() }
}
