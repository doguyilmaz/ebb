actor AppLibraryFeedDrain {
    private(set) var stopped = false
    private var waiter: CheckedContinuation<Void, Never>?
    func stop() { stopped = true; waiter?.resume(); waiter = nil }
    func waitUntilStopped() async { if !stopped { await withCheckedContinuation { waiter = $0 } } }
}
