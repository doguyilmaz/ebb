import Foundation

actor ReviewResponseGate {
    let endpoint: String
    private var response: CheckedContinuation<Void, Never>?
    private var observer: CheckedContinuation<Void, Never>?
    private var started = false
    private var released = false

    init(endpoint: String) { self.endpoint = endpoint }

    func pause(_ endpoint: String) async {
        guard endpoint == self.endpoint, !started, !released else { return }
        started = true
        observer?.resume(); observer = nil
        await withCheckedContinuation { response = $0 }
    }

    func waitUntilHeld() async {
        if started { return }
        await withCheckedContinuation { observer = $0 }
    }

    func release() { released = true; response?.resume(); response = nil }
}
