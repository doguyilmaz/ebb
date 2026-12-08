actor AppLibraryStopGate {
    private var released = false
    private var entered = false
    private var held: [CheckedContinuation<Void, Never>] = []
    private var observers: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        entered = true
        let values = observers; observers = []; values.forEach { $0.resume() }
        if !released { await withCheckedContinuation { held.append($0) } }
    }
    func waitUntilEntered() async {
        if !entered { await withCheckedContinuation { observers.append($0) } }
    }
    func release() {
        released = true
        let values = held; held = []; values.forEach { $0.resume() }
    }
}
