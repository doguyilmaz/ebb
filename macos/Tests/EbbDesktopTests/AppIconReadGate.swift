import CoreGraphics

actor AppIconReadGate {
    private var requests: Set<String> = []
    private var responses: [String: CheckedContinuation<CGImage?, Never>] = [:]
    private var observers: [String: CheckedContinuation<Void, Never>] = [:]
    func read(_ path: String) async -> CGImage? {
        requests.insert(path); observers.removeValue(forKey: path)?.resume()
        return await withCheckedContinuation { responses[path] = $0 }
    }
    func waitUntilRequested(_ path: String) async {
        if requests.contains(path) { return }
        await withCheckedContinuation { observers[path] = $0 }
    }
    func release(_ path: String, image: CGImage?) { responses.removeValue(forKey: path)?.resume(returning: image) }
}
