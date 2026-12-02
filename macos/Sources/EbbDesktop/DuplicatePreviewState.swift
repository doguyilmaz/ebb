import AppKit
import Combine
import EbbRuntime

@MainActor
final class DuplicatePreviewState: ObservableObject {
    @Published private(set) var phase: DuplicatePreviewPhase = .idle
    @Published private(set) var pageNumber = 1
    @Published private(set) var pageCount: Int?
    @Published private(set) var isLoading = false
    @Published private(set) var contentID = UUID()
    @Published private(set) var detailFailure: String?
    @Published private(set) var failedPage: DuplicatePreviewRequest?
    private var task: Task<Void, Never>?
    private var generation = UUID()
    private var loadedRequest: DuplicatePreviewRequest?
    private var pendingRequest: DuplicatePreviewRequest?
    private var detailAttempted = false
    private let load: @Sendable (DuplicatePreviewRequest) async throws -> DuplicatePreview
    private let cache: DuplicatePreviewCache?
    private let fileChanged: @MainActor () -> Void
    init(load: @escaping @Sendable (DuplicatePreviewRequest) async throws -> DuplicatePreview = { try await DuplicatePreviewLoader.shared.load($0) },
         cache: DuplicatePreviewCache? = nil, request: DuplicatePreviewRequest? = nil,
         fileChanged: @escaping @MainActor () -> Void = {}) {
        self.load = load; self.cache = cache; self.fileChanged = fileChanged
        if let request, let restored = cache?.mostRecentPage(for: request), let cached = cache?.preview(for: restored) {
            phase = .ready(cached.image, cached.detail); pageNumber = restored.page; pageCount = cached.pageCount
            loadedRequest = restored
        }
    }
    var isLoadingDetail: Bool {
        isLoading && pendingRequest?.resolution == .inspection &&
        pendingRequest?.selectingResolution(.thumbnail) == loadedRequest?.selectingResolution(.thumbnail)
    }

    var inspectionBookmark: PhotoInspectionBookmark? {
        loadedRequest.flatMap { cache?.inspection(for: $0) }
    }

    func photoDimensions(for request: DuplicatePreviewRequest) -> String? {
        guard !request.isPDF, loadedRequest?.selectingResolution(request.resolution) == request,
              case let .ready(_, dimensions) = phase else { return nil }
        return dimensions
    }

    func improveDetail() {
        guard !isLoading, failedPage == nil, !detailAttempted, let request = loadedRequest, request.resolution == .thumbnail,
              case .ready = phase else { return }
        detailAttempted = true
        start(request.selectingResolution(.inspection))
    }

    func retryDetail() { detailAttempted = false; improveDetail() }

    @discardableResult
    func showPage(_ number: Int, for request: DuplicatePreviewRequest, followingLinkedPage: Bool = false) -> Bool {
        guard request.isPDF, number > 0,
              (loadedRequest ?? pendingRequest).map(document) == document(request),
              followingLinkedPage || !isLoading || isLoadingDetail,
              pageCount.map({ number <= $0 }) ?? (followingLinkedPage && pendingRequest != nil) else { return false }
        let destination = request.selectingPage(number).selectingResolution(.thumbnail)
        if pendingRequest?.selectingResolution(.thumbnail) == destination { return true }
        if loadedRequest?.selectingResolution(.thumbnail) == destination {
            if pendingRequest != nil {
                task?.cancel(); task = nil; generation = UUID()
                pendingRequest = nil; isLoading = false
            }
            failedPage = nil
        } else {
            read(destination, keepingOpenPage: true)
        }
        return true
    }

    func pageForLink(in request: DuplicatePreviewRequest) -> Int? {
        guard let active = pendingRequest ?? loadedRequest, document(active) == document(request) else { return nil }
        return active.page
    }

    private func document(_ request: DuplicatePreviewRequest) -> DuplicatePreviewRequest {
        request.selectingPage(1).selectingResolution(.thumbnail)
    }

    func retryPage() {
        guard !isLoading, let failedPage else { return }
        read(failedPage, keepingOpenPage: true)
    }

    func retryPreview() {
        guard case .failed(_, let request?) = phase else { return }
        start(request)
    }

    func acceptVerifiedPDFFrame(_ frame: PDFComparisonPreviewFrame?) {
        _ = cancel()
        guard let frame else { return }
        accept(frame.image, detail: frame.detail, pageCount: frame.pageCount, request: frame.request)
    }

    func hasOpenPDF(_ request: DuplicatePreviewRequest) -> Bool {
        request.isPDF && loadedRequest.map(document) == document(request) && pageCount != nil
    }

    func cachedLinkedPage(_ request: DuplicatePreviewRequest) -> PDFComparisonPreviewFrame? {
        if let loadedRequest, loadedRequest.selectingResolution(.thumbnail) == request,
           case let .ready(image, detail) = phase {
            return .init(image: image, detail: detail, pageCount: pageCount, request: loadedRequest)
        }
        guard let restored = cache?.bestRequest(for: request), let cached = cache?.preview(for: restored) else { return nil }
        return .init(image: cached.image, detail: cached.detail, pageCount: cached.pageCount, request: restored)
    }

    func readLinkedPage(_ request: DuplicatePreviewRequest) async throws -> PDFComparisonPreviewFrame {
        let preview = try await load(request)
        try Task.checkCancellation()
        return PDFComparisonPreviewFrame(preview, request: request)
    }

    func stopIndependentRead() {
        guard task != nil else { return }
        if isLoadingDetail { detailAttempted = false }
        task?.cancel()
        task = nil
        generation = UUID()
        pendingRequest = nil
        isLoading = false
    }

    func acceptLinkedPage(_ frame: PDFComparisonPreviewFrame) {
        detailFailure = nil
        failedPage = nil
        cache?.insert(frame.image, detail: frame.detail, pageCount: frame.pageCount, for: frame.request)
        accept(frame.image, detail: frame.detail, pageCount: frame.pageCount, request: frame.request)
    }

    func rejectChangedLinkedFile(_ request: DuplicatePreviewRequest, error: DuplicatePreviewError) {
        guard hasOpenPDF(request) else { return }
        invalidatePreview(request, error: error)
    }

    private func invalidatePreview(_ request: DuplicatePreviewRequest, error: DuplicatePreviewError) {
        cache?.discardFile(for: request)
        cancel()
        phase = .failed(error.localizedDescription, retry: nil)
        if error == .changed { fileChanged() }
    }

    func start(_ request: DuplicatePreviewRequest) {
        read(request, keepingOpenPage: false)
    }

    private func read(_ request: DuplicatePreviewRequest, keepingOpenPage: Bool) {
        task?.cancel(); task = nil
        let generation = UUID(); self.generation = generation
        let upgrading = request.resolution == .inspection &&
            loadedRequest?.selectingResolution(.thumbnail) == request.selectingResolution(.thumbnail)
        let paging = keepingOpenPage && request.isPDF &&
            loadedRequest.map(document) == document(request)
        detailFailure = nil
        if failedPage != nil { failedPage = nil }
        if let restored = cache?.bestRequest(for: request), let cached = cache?.preview(for: restored) {
            accept(cached.image, detail: cached.detail, pageCount: cached.pageCount, request: restored)
            return
        }
        pendingRequest = request
        isLoading = true
        if case .ready = phase {} else { phase = .loading }
        let load = load
        task = Task { [weak self] in
            do {
                let preview = try await load(request)
                guard !Task.isCancelled, let self, self.generation == generation else { return }
                let bitmap = NSBitmapImageRep(cgImage: preview.image)
                let image = NSImage(size: NSSize(width: preview.image.width, height: preview.image.height))
                image.addRepresentation(bitmap)
                cache?.insert(image, detail: preview.detail, pageCount: preview.pageCount, for: request)
                accept(image, detail: preview.detail, pageCount: preview.pageCount, request: request)
            } catch {
                guard !Task.isCancelled, let self, self.generation == generation else { return }
                switch error {
                case let issue as DuplicatePreviewError where issue == .changed || issue == .unverified:
                    invalidatePreview(request, error: issue)
                    return
                case DuplicatePreviewError.unavailable where paging:
                    failedPage = request
                case DuplicatePreviewError.unsupported, DuplicatePreviewError.tooLarge, DuplicatePreviewError.invalidPage:
                    phase = .failed(error.localizedDescription, retry: nil); loadedRequest = nil
                default:
                    if upgrading { detailFailure = error.localizedDescription }
                    else { phase = .failed(error.localizedDescription, retry: request); loadedRequest = nil }
                }
                isLoading = false; pendingRequest = nil; task = nil
            }
        }
    }

    private func accept(_ image: NSImage, detail: String, pageCount: Int?, request: DuplicatePreviewRequest) {
        if loadedRequest?.selectingResolution(.thumbnail) != request.selectingResolution(.thumbnail) {
            contentID = UUID(); detailAttempted = false
        }
        loadedRequest = request; pendingRequest = nil
        phase = .ready(image, detail); pageNumber = request.page; self.pageCount = pageCount
        isLoading = false; task = nil
    }
    @discardableResult
    func cancel() -> Task<Void, Never>? {
        let retired = task; retired?.cancel(); task = nil; generation = UUID()
        phase = .idle; pageNumber = 1; pageCount = nil; isLoading = false
        loadedRequest = nil; pendingRequest = nil; detailFailure = nil; failedPage = nil
        detailAttempted = false; contentID = UUID()
        return retired
    }
    deinit { task?.cancel() }
}
