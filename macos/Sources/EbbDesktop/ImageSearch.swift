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
    @Published private(set) var disconnectedResultID: String?
    private let compare: Compare
    private var job: ImageSearchJob?
    private var pendingRetirement: ImageSearchJob?
    private weak var displayClient: (any ImageCatalogClient)?
    private var worker: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private var revision = UUID()
    private var progressGate = ImageSearchProgressGate()
    private var previewTasks: [UUID: Task<[DuplicatePreview], Error>] = [:]
    private var previewTail: Task<Void, Never>?
    // Paired PDF reads only reuse the last verified reference thumbnail.
    private var pdfReferencePreview: (owner: ObjectIdentifier, request: DuplicatePreviewRequest, preview: DuplicatePreview)?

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
            displayClient === client && ($0.comparison.pdfPageCount != nil) == (request.kind == .pdf) ? $0 : nil
        }
        if display == nil { displayClient = nil; disconnectedResultID = nil }
        previousWork?.cancel(); expiry?.cancel()
        let previews = retirePreviews()
        let token = UUID(), next = ImageSearchJob(client: client, request: request), compare = compare
        progressGate = ImageSearchProgressGate()
        revision = token; phase = .discovering(request, snapshot: nil, previous: display)
        let task = Task { [weak self] in
            for preview in previews { _ = await preview.result }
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
                    guard state.id == request.id, state.path == request.path, state.kind == request.kind else { throw EbbClientError.invalidResponse }
                    if state.state == "ready" { break }
                    if state.state == "cancelled" { self?.phase = .stopped(display); return }
                    guard state.state == "running" || state.state == "cancelling" else {
                        throw EbbClientError.http(status: 409, message: state.error ?? "This inventory is no longer available. Search again.", code: "image-catalog-unavailable")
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
                      (result.comparison.pdfPageCount != nil) == (request.kind == .pdf),
                      result.comparison.reference.path == referencePath, result.expires > Date() else { throw EbbClientError.invalidResponse }
                self?.accept(result, client: client, token: token)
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
        cancel(clear: clear, disconnectedFolder: nil)
    }

    @discardableResult
    func volumeUnmounted(at mount: String) -> Task<Void, Never>? {
        if let result = phase.displayed, result.id != disconnectedResultID,
           DuplicateSearchScope.contains(result.summary.root, in: mount) {
            disconnectedResultID = result.id
        }
        let folder: String?
        switch phase {
        case .discovering(let request, _, _): folder = request.path
        case .comparing: folder = job?.request.path
        case .ready(let result): folder = result.summary.root
        default: folder = nil
        }
        guard let folder, DuplicateSearchScope.contains(folder, in: mount) else { return nil }
        return cancel(clear: false, disconnectedFolder: folder)
    }

    private func cancel(clear: Bool, disconnectedFolder: String?) -> Task<Void, Never> {
        let request = pendingRetirement ?? job, previousWork = worker
        let display = clear ? nil : phase.displayed
        if clear { displayClient = nil; disconnectedResultID = nil }
        previousWork?.cancel(); expiry?.cancel()
        let previews = retirePreviews()
        let token = UUID(); revision = token
        phase = request == nil && display == nil ? .idle : .cancelling(display)
        let task = Task { [weak self] in
            for preview in previews { _ = await preview.result }
            let released = await request?.release() ?? true
            await previousWork?.value
            guard self?.revision == token else { return }
            self?.pendingRetirement = released ? nil : request
            self?.job = nil
            if !released {
                self?.phase = .failed(display, "The image search couldn’t be stopped. Reconnect to check its status.")
            } else if let disconnectedFolder {
                self?.phase = .disconnected(display, folder: disconnectedFolder)
            } else {
                self?.phase = clear ? .idle : .stopped(display)
            }
        }
        worker = task
        return task
    }
    func stop() async { await cancel(clear: true).value }

    func loadPreview(_ request: DuplicatePreviewRequest, resultID: String) async throws -> DuplicatePreview {
        try await loadPreviews([request], resultID: resultID)[0]
    }

    func loadPhotoPair(_ request: PhotoWipeRequest) async throws -> [DuplicatePreview] {
        guard let (_, result) = activePreviewCatalog(id: request.resultID), result.comparison.pdfPageCount == nil,
              request.reference == result.comparison.reference, request.candidate.path != request.reference.path,
              !request.reference.isPDF, !request.candidate.isPDF,
              request.reference.page == 1, request.candidate.page == 1 else {
            throw DuplicatePreviewError.unverified
        }
        return try await loadPreviews([request.reference, request.candidate].map { $0.selectingResolution(.inspection) },
                                      resultID: request.resultID)
    }

    func loadPDFPages(_ request: PDFComparisonPreviewRequest) async throws -> [DuplicatePreview] {
        guard let (_, result) = activePreviewCatalog(id: request.resultID), result.comparison.pdfPageCount != nil,
              result.comparison.reference.selectingPage(request.page) == request.reference,
              request.candidate.map({ $0.page == request.page && $0.path != request.reference.path }) ?? true else {
            throw DuplicatePreviewError.unverified
        }
        return try await loadPreviews(request.files, resultID: request.resultID, pdfReference: request.reference)
    }

    private func loadPreviews(_ requests: [DuplicatePreviewRequest], resultID: String,
                              pdfReference: DuplicatePreviewRequest? = nil) async throws -> [DuplicatePreview] {
        let (owner, result) = try previewOwner(requests, id: resultID)
        let previous = previewTail, token = UUID()
        let task = Task { [weak self] () throws -> [DuplicatePreview] in
            await previous?.value
            try Task.checkCancellation()
            guard let _ = try self?.previewOwner(requests, id: resultID) else { throw CancellationError() }
            let ownerID = ObjectIdentifier(owner)
            do {
                try await Self.checkPreviews(requests, owner: owner, result: result)
                var previews: [DuplicatePreview] = []
                for request in requests {
                    try Task.checkCancellation()
                    if request == pdfReference, let cached = self?.pdfReferencePreview,
                       cached.owner == ownerID, cached.request == request {
                        try await DuplicatePreviewLoader.shared.revalidateLocalFile(request)
                        previews.append(cached.preview)
                    } else {
                        previews.append(try await DuplicatePreviewLoader.shared.load(request))
                    }
                }
                try await Self.checkPreviews(requests, owner: owner, result: result)
                try Task.checkCancellation()
                guard let current = try self?.previewOwner(requests, id: resultID), current.0 === owner else { throw CancellationError() }
                if let pdfReference, let preview = previews.first {
                    self?.pdfReferencePreview = (ownerID, pdfReference, preview)
                }
                return previews
            } catch let error as DuplicatePreviewError where error == .changed || error == .unverified {
                if self?.pdfReferencePreview?.owner == ownerID { self?.pdfReferencePreview = nil }
                throw error
            }
        }
        previewTasks[token] = task
        previewTail = Task { _ = await task.result }
        defer { previewTasks[token] = nil; if previewTasks.isEmpty { previewTail = nil } }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    func canLoadPreviews(for id: String) -> Bool { activePreviewCatalog(id: id) != nil }

    func canRevealResult(_ id: String) -> Bool { phase.displayed?.id == id && id != disconnectedResultID }

    func verifyForExactSearch(_ request: DuplicatePreviewRequest, resultID: String, client: EbbClient) async throws {
        let (job, result) = try previewOwner([request], id: resultID)
        guard job.client === client else { throw DuplicatePreviewError.unverified }
        try await Self.checkPreviews([request], owner: job, result: result)
        guard let (current, _) = activePreviewCatalog(id: resultID), current === job else { throw DuplicatePreviewError.unverified }
    }

    private func activePreviewCatalog(id: String) -> (ImageSearchJob, ImageCatalogComparisonResult)? {
        guard id != disconnectedResultID, case .ready(let result) = phase, result.id == id, result.expires > Date(),
              let job, job.request.id == id else { return nil }
        return (job, result)
    }

    private func previewOwner(_ requests: [DuplicatePreviewRequest], id: String) throws -> (ImageSearchJob, ImageCatalogComparisonResult) {
        guard let (job, result) = activePreviewCatalog(id: id), requests.allSatisfy({
            (1...(result.comparison.pdfPageCount ?? 1)).contains($0.page) && result.containsPreviewSource($0)
        }) else { throw DuplicatePreviewError.unverified }
        return (job, result)
    }
    private static func checkPreviews(_ requests: [DuplicatePreviewRequest], owner: ImageSearchJob, result: ImageCatalogComparisonResult) async throws {
        try Task.checkCancellation()
        let check: ImageCatalogCheck
        do { check = try await owner.client.checkImageCatalog(id: result.id, paths: requests.map(\.path)) }
        catch {
            try Task.checkCancellation()
            if case EbbClientError.http(_, _, let code) = error {
                if code == "image-catalog-changed" { throw DuplicatePreviewError.changed }
                if code == "image-catalog-expired" { throw DuplicatePreviewError.unverified }
            }
            throw error
        }
        try Task.checkCancellation()
        guard check.id == result.id, check.root == result.summary.root, check.candidates.count == requests.count,
              zip(check.candidates, requests).allSatisfy({ file, request in
                  file.path == request.path && file.logicalBytes == request.logicalBytes &&
                  file.modified == request.modified && file.stamp == request.stamp
              }) else { throw DuplicatePreviewError.changed }
        guard result.expires > Date() else { throw DuplicatePreviewError.unverified }
    }
    private func retirePreviews() -> [Task<[DuplicatePreview], Error>] {
        pdfReferencePreview = nil
        let tasks = Array(previewTasks.values)
        tasks.forEach { $0.cancel() }
        return tasks
    }

    private func update(_ progress: ImageCatalogComparisonProgress, previous: ImageCatalogComparisonResult?, token: UUID) {
        guard revision == token, !Task.isCancelled, progressGate.accepts(progress) else { return }
        phase = .comparing(progress, previous: previous)
    }
    private func accept(_ result: ImageCatalogComparisonResult, client: any ImageCatalogClient, token: UUID) {
        if disconnectedResultID != nil { disconnectedResultID = nil }
        displayClient = client
        phase = .ready(result)
        expiry = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(min(86_400, max(0, result.expires.timeIntervalSinceNow)) * 1_000_000_000)) }
            catch { return }
            guard self?.revision == token else { return }
            self?.pdfReferencePreview = nil
            self?.phase = .expired(result)
        }
    }
    deinit { worker?.cancel(); expiry?.cancel(); previewTasks.values.forEach { $0.cancel() } }
}
