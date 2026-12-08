import EbbRuntime

actor DuplicatePreviewGate {
    private var pending: CheckedContinuation<DuplicatePreview, Error>?
    private var started: CheckedContinuation<Void, Never>?
    func load() async throws -> DuplicatePreview {
        try await withCheckedThrowingContinuation { continuation in
            pending = continuation; started?.resume(); started = nil
        }
    }
    func waitUntilStarted() async {
        if pending != nil { return }
        await withCheckedContinuation { started = $0 }
    }
    func release(_ preview: DuplicatePreview? = nil) {
        if let preview { pending?.resume(returning: preview) }
        else { pending?.resume(throwing: CancellationError()) }
        pending = nil
    }
    func fail(with error: DuplicatePreviewError) {
        pending?.resume(throwing: error)
        pending = nil
    }
}
