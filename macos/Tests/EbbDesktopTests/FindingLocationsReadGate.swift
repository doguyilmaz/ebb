import EbbCore
@testable import EbbDesktop

actor FindingLocationsReadGate {
    private var pending: [Int: CheckedContinuation<[Target], any Error>] = [:]
    private var count = 0
    private var observers: [(Int, CheckedContinuation<Void, Never>)] = []
    func read(_ request: FindingLocationsRequest) async throws -> [Target] {
        try await withCheckedThrowingContinuation { continuation in
            pending[count] = continuation; count += 1
            let ready = observers.filter { count >= $0.0 }
            observers.removeAll { count >= $0.0 }
            for (_, observer) in ready { observer.resume() }
        }
    }
    func waitForReads(_ value: Int) async {
        if count >= value { return }
        await withCheckedContinuation { observers.append((value, $0)) }
    }
    func deliver(_ targets: [Target], at index: Int) { pending.removeValue(forKey: index)?.resume(returning: targets) }
}
