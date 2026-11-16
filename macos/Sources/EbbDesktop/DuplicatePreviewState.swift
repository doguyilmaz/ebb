import AppKit
import Combine
import EbbRuntime

@MainActor
final class DuplicatePreviewState: ObservableObject {
    @Published private(set) var phase: DuplicatePreviewPhase = .idle
    private var task: Task<Void, Never>?
    private var generation = UUID()
    private let load: @Sendable (DuplicatePreviewRequest) async throws -> DuplicatePreview
    init(load: @escaping @Sendable (DuplicatePreviewRequest) async throws -> DuplicatePreview = { try await DuplicatePreviewLoader.shared.load($0) }) { self.load = load }
    func start(_ request: DuplicatePreviewRequest) {
        cancel()
        let generation = UUID(); self.generation = generation; phase = .loading
        let load = load
        task = Task { [weak self] in
            do {
                let preview = try await load(request)
                guard !Task.isCancelled, let self, self.generation == generation else { return }
                guard let image = NSImage(data: preview.png) else { throw DuplicatePreviewError.unavailable }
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
