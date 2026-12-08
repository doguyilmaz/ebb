import EbbRuntime

actor ImageSimilarityProbe {
    private(set) var reads: [DuplicatePreviewRequest] = []
    private(set) var steps: [ImageSimilarityProgress] = []
    private let holdAt: Int
    private var held = false
    private var released = false
    private var continuation: CheckedContinuation<Void, Never>?
    init(holdAt: Int) { self.holdAt = holdAt }
    func record(_ request: DuplicatePreviewRequest) { reads.append(request) }
    func progress(_ value: ImageSimilarityProgress, onHold: @Sendable () -> Void) async {
        steps.append(value)
        if value.completed == holdAt { await holdRead(onHold: onHold) }
    }
    func holdRead(onHold: @Sendable () -> Void) async {
        guard !held, !released else { return }
        held = true
        await withCheckedContinuation {
            continuation = $0
            onHold()
        }
    }
    func release() { released = true; continuation?.resume(); continuation = nil }
}
