import AppKit
import Combine
import EbbRuntime

@MainActor
final class DuplicatePreviewState: ObservableObject {
    @Published private(set) var phase: DuplicatePreviewPhase = .idle
    @Published private(set) var pageNumber = 1
    @Published private(set) var pageCount: Int?
    @Published private(set) var isLoading = false
    private var task: Task<Void, Never>?
    private var generation = UUID()
    private let load: @Sendable (DuplicatePreviewRequest) async throws -> DuplicatePreview
    private let cache: DuplicatePreviewCache?
    init(load: @escaping @Sendable (DuplicatePreviewRequest) async throws -> DuplicatePreview = { try await DuplicatePreviewLoader.shared.load($0) }, cache: DuplicatePreviewCache? = nil, request: DuplicatePreviewRequest? = nil) {
        self.load = load; self.cache = cache
        if let request, let restored = cache?.mostRecentPage(for: request), let cached = cache?.preview(for: restored) {
            phase = .ready(cached.image, cached.detail); pageNumber = restored.page; pageCount = cached.pageCount
        }
    }
    func showPage(_ number: Int, for request: DuplicatePreviewRequest) {
        guard !isLoading, let pageCount, (1...pageCount).contains(number) else { return }
        start(request.selectingPage(number))
    }
    func start(_ request: DuplicatePreviewRequest) {
        task?.cancel(); task = nil
        let generation = UUID(); self.generation = generation
        if let cached = cache?.preview(for: request) {
            phase = .ready(cached.image, cached.detail); pageNumber = request.page; pageCount = cached.pageCount; isLoading = false; return
        }
        isLoading = true
        if case .ready = phase {} else { phase = .loading }
        let load = load
        task = Task { [weak self] in
            do {
                let preview = try await load(request)
                guard !Task.isCancelled, let self, self.generation == generation else { return }
                guard let image = NSImage(data: preview.png) else { throw DuplicatePreviewError.unavailable }
                cache?.insert(image, detail: preview.detail, pageCount: preview.pageCount, for: request)
                phase = .ready(image, preview.detail); pageNumber = request.page; pageCount = preview.pageCount; isLoading = false; task = nil
            } catch {
                guard !Task.isCancelled, let self, self.generation == generation else { return }
                phase = .failed(error.localizedDescription); isLoading = false; task = nil
            }
        }
    }
    @discardableResult
    func cancel() -> Task<Void, Never>? {
        let retired = task; retired?.cancel(); task = nil; generation = UUID()
        phase = .idle; pageNumber = 1; pageCount = nil; isLoading = false
        return retired
    }
    deinit { task?.cancel() }
}
