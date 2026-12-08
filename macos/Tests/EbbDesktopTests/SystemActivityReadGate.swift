import EbbRuntime

actor SystemActivityReadGate {
    private(set) var requests: [Bool] = []
    private var pending: [Int: CheckedContinuation<SystemActivitySnapshot, any Error>] = [:]
    private var observers: [(Int, CheckedContinuation<Void, Never>)] = []

    func read(reset: Bool) async throws -> SystemActivitySnapshot {
        try await withCheckedThrowingContinuation { continuation in
            let index = requests.count
            requests.append(reset); pending[index] = continuation
            let ready = observers.filter { requests.count >= $0.0 }
            observers.removeAll { requests.count >= $0.0 }
            for (_, observer) in ready { observer.resume() }
        }
    }

    func waitForRequests(_ count: Int) async {
        if requests.count >= count { return }
        await withCheckedContinuation { observers.append((count, $0)) }
    }

    func deliver(_ snapshot: SystemActivitySnapshot, at index: Int) {
        pending.removeValue(forKey: index)?.resume(returning: snapshot)
    }
}
