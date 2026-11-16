import EbbRuntime

actor DuplicatePreviewGate {
    private var pending: CheckedContinuation<DuplicatePreview, Never>?
    private var started: CheckedContinuation<Void, Never>?
    func load() async -> DuplicatePreview {
        await withCheckedContinuation { continuation in
            pending = continuation; started?.resume(); started = nil
        }
    }
    func waitUntilStarted() async {
        if pending != nil { return }
        await withCheckedContinuation { started = $0 }
    }
    func release(_ preview: DuplicatePreview = .init(png: .init(), detail: "unused")) { pending?.resume(returning: preview); pending = nil }
}
