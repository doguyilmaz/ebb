import Foundation

actor AppIconReadGate {
    private var requests: Set<String> = []
    private var responses: [String: CheckedContinuation<Data?, Never>] = [:]
    private var observers: [String: CheckedContinuation<Void, Never>] = [:]
    func read(_ path: String) async -> Data? {
        requests.insert(path); observers.removeValue(forKey: path)?.resume()
        return await withCheckedContinuation { responses[path] = $0 }
    }
    func waitUntilRequested(_ path: String) async {
        if requests.contains(path) { return }
        await withCheckedContinuation { observers[path] = $0 }
    }
    func release(_ path: String, data: Data?) { responses.removeValue(forKey: path)?.resume(returning: data) }
}
