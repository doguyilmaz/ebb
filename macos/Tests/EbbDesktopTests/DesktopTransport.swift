import Foundation

actor DesktopTransport {
    static let shared = DesktopTransport()
    private var counts: [String: Int] = [:]
    private var held: CheckedContinuation<Void, Never>?
    private var started: CheckedContinuation<Void, Never>?
    private var isHeld = false

    func reset() { held?.resume(); held = nil; counts = [:]; isHeld = false }
    func count(_ endpoint: String) -> Int { counts[endpoint, default: 0] }
    func waitUntilHeld() async {
        if isHeld { return }
        await withCheckedContinuation { started = $0 }
    }
    func release() { held?.resume(); held = nil }

    func respond(_ request: URLRequest) async throws -> Data {
        let url = request.url!
        let endpoint = url.lastPathComponent
        counts[endpoint, default: 0] += 1
        let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "path" }?.value ?? "/scan"
        if endpoint == "children" && path == "/scan/slow" {
            isHeld = true
            started?.resume(); started = nil
            await withCheckedContinuation { held = $0 }
        }
        let object: [String: Any]
        switch endpoint {
        case "health": object = ["ok": true, "version": "0.2.0", "allowed": true]
        case "children": object = ["path": path, "items": [["path": path + "/item", "name": path, "kind": "file", "alloc": 100, "bytes": 100, "files": 1, "modified": 1]]]
        case "tree": object = ["path": path, "root": ["id": 1, "name": path, "kind": 0, "alloc": 100, "unique": 100, "files": 1, "children": []]]
        case "history": object = ["snapshots": []]
        case "ops": object = ["ops": []]
        case "duplicates": object = ["running": false, "stopped": false, "result": NSNull(), "error": ""]
        default: throw URLError(.badURL)
        }
        return try JSONSerialization.data(withJSONObject: object)
    }
}
