import Combine
import EbbCore
import EbbRuntime
import Foundation

/// Native presentation owner. Every task retains its original client, and a
/// replacement waits for retirement and analysis to finish before it starts.
@MainActor
final class ImageSearch: ObservableObject {
    typealias Compare = @Sendable (ImageCatalogState, ImageCatalogRequest, String, any ImageCatalogClient, @escaping @Sendable (ImageCatalogComparisonProgress) async -> Void) async throws -> ImageCatalogComparisonResult
    @Published private(set) var phase: ImageSearchPhase = .idle
    private let compare: Compare
    private var job: ImageSearchJob?
    private var pendingRetirement: ImageSearchJob?
    private var worker: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private var revision = UUID()
    private var progressGate = ImageSearchProgressGate()

    init() {
        let comparison = ImageCatalogComparison()
        compare = { try await comparison.compare(state: $0, request: $1, referencePath: $2, client: $3, progress: $4) }
    }
    init(compare: @escaping Compare) { self.compare = compare }
    var isBusy: Bool { phase.isBusy }

    @discardableResult
    func search(_ request: ImageCatalogRequest, referencePath: String, client: any ImageCatalogClient) -> Task<Void, Never> {
        let previous = pendingRetirement ?? job, previousWork = worker
        let display = phase.displayed.flatMap {
            previous?.client === client && $0.summary.root == request.path && $0.comparison.reference.path == referencePath ? $0 : nil
        }
        previousWork?.cancel(); expiry?.cancel()
        let token = UUID(), next = ImageSearchJob(client: client, request: request), compare = compare
        progressGate = ImageSearchProgressGate()
        revision = token; phase = .discovering(request, snapshot: nil, previous: display)
        let task = Task { [weak self] in
            let released = await previous?.release() ?? true
            await previousWork?.value
            guard self?.revision == token, !Task.isCancelled else { return }
            guard released else {
                self?.pendingRetirement = previous
                self?.phase = .failed(display, "The previous image search couldn’t be stopped. Reconnect to its source or try again.")
                return
            }
            self?.pendingRetirement = nil
            do {
                self?.job = next
                next.started = true
                var state = try await client.startImageCatalog(request)
                while true {
                    try Task.checkCancellation()
                    guard self?.revision == token else { _ = await next.release(); return }
                    guard state.id == request.id, state.path == request.path else { throw EbbClientError.invalidResponse }
                    if state.state == "ready" { break }
                    if state.state == "cancelled" { self?.phase = .stopped(display); return }
                    guard state.state == "running" || state.state == "cancelling" else {
                        throw EbbClientError.http(status: 409, message: state.error ?? "This image inventory is no longer available. Search again.", code: "image-catalog-unavailable")
                    }
                    self?.phase = .discovering(request, snapshot: state, previous: display)
                    // Bounded polling belongs only to this active private job.
                    try await Task.sleep(nanoseconds: 350_000_000)
                    state = try await client.imageCatalog(id: request.id)
                }
                let result = try await compare(state, request, referencePath, client) { [weak self] update in
                    await self?.update(update, previous: display, token: token)
                }
                try Task.checkCancellation()
                guard self?.revision == token else { _ = await next.release(); return }
                guard result.id == request.id, result.summary.root == request.path,
                      result.comparison.reference.path == referencePath, result.expires > Date() else { throw EbbClientError.invalidResponse }
                self?.accept(result, token: token)
            } catch {
                let cancelled = Task.isCancelled
                let released = await next.release()
                guard self?.revision == token else { return }
                if !released { self?.pendingRetirement = next }
                self?.phase = cancelled ? .stopped(display) : .failed(display, error.localizedDescription)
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
        phase = request == nil ? .idle : .cancelling(display)
        let task = Task { [weak self] in
            let released = await request?.release() ?? true
            await previousWork?.value
            guard self?.revision == token else { return }
            self?.pendingRetirement = released ? nil : request
            self?.job = nil
            self?.phase = released ? (clear ? .idle : .stopped(display)) : .failed(display, "The image search couldn’t be stopped. Reconnect to check its status.")
        }
        worker = task
        return task
    }
    func stop() async { await cancel(clear: true).value }

    private func update(_ progress: ImageCatalogComparisonProgress, previous: ImageCatalogComparisonResult?, token: UUID) {
        guard revision == token, !Task.isCancelled, progressGate.accepts(progress) else { return }
        phase = .comparing(progress, previous: previous)
    }
    private func accept(_ result: ImageCatalogComparisonResult, token: UUID) {
        phase = .ready(result)
        expiry = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(min(86_400, max(0, result.expires.timeIntervalSinceNow)) * 1_000_000_000)) }
            catch { return }
            guard self?.revision == token else { return }
            self?.phase = .expired(result)
        }
    }
    deinit { worker?.cancel(); expiry?.cancel() }
}
