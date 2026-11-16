import AppKit
import Combine
import EbbRuntime

@MainActor
final class DuplicatePreviewState: ObservableObject {
    @Published private(set) var phase: DuplicatePreviewPhase = .idle
    private var task: Task<Void, Never>?
    private var generation = UUID()
    private let load: @Sendable (DuplicatePreviewRequest) async throws -> DuplicatePreview
    private let cache: DuplicatePreviewCache?
    init(load: @escaping @Sendable (DuplicatePreviewRequest) async throws -> DuplicatePreview = { try await DuplicatePreviewLoader.shared.load($0) }, cache: DuplicatePreviewCache? = nil, request: DuplicatePreviewRequest? = nil) {
        self.load = load; self.cache = cache
        if let request, let cached = cache?.preview(for: request) { phase = .ready(cached.image, cached.detail) }
    }
    func start(_ request: DuplicatePreviewRequest) {
        task?.cancel(); task = nil
        let generation = UUID(); self.generation = generation
        if let cached = cache?.preview(for: request) { phase = .ready(cached.image, cached.detail); return }
        phase = .loading
        let load = load
        task = Task { [weak self] in
            do {
                let preview = try await load(request)
                guard !Task.isCancelled, let self, self.generation == generation else { return }
                guard let image = NSImage(data: preview.png) else { throw DuplicatePreviewError.unavailable }
                cache?.insert(image, detail: preview.detail, for: request)
                phase = .ready(image, preview.detail); task = nil
            } catch {
                guard !Task.isCancelled, let self, self.generation == generation else { return }
                phase = .failed(error.localizedDescription); task = nil
            }
        }
    }
    func cancel() { task?.cancel(); task = nil; generation = UUID(); phase = .idle }
    deinit { task?.cancel() }
}
