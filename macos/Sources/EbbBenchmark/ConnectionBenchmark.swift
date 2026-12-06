import EbbCore
import Foundation

struct ConnectionBenchmark {
    static func run(baseURL: URL, tokenFile: URL) async throws {
        let tokenData = try Data(contentsOf: tokenFile)
        guard tokenData.count <= 4096, let token = String(data: tokenData, encoding: .utf8) else { throw URLError(.userAuthenticationRequired) }
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: baseURL, token: token.trimmingCharacters(in: .whitespacesAndNewlines), session: session)
        let modes: [(String, Int, @Sendable () async throws -> (Status, ConnectionSnapshot))] = [
            ("previous-parallel", 3, { try await previous(client) }),
            ("legacy-two-stage", 3, { try await legacy(client) }),
            ("connection-snapshot", 1, { try await snapshot(client) })
        ]
        let expected = try await snapshot(client)
        for mode in modes { try verify(try await mode.2(), expected: expected) }
        var samples = Array(repeating: [Double](), count: modes.count)
        for iteration in 0..<101 {
            // Rotate the first mode so a fixed order does not own every warm-up advantage.
            for offset in modes.indices {
                let index = (iteration + offset) % modes.count
                let start = ProcessInfo.processInfo.systemUptime
                let value = try await modes[index].2()
                try verify(value, expected: expected)
                samples[index].append((ProcessInfo.processInfo.systemUptime - start) * 1000)
            }
        }
        let records: [[String: Any]] = modes.indices.map { index in
            ["kind": modes[index].0, "requestsPerFetch": modes[index].1, "milliseconds": samples[index]]
        }
        let data = try JSONSerialization.data(withJSONObject: ["iterationsPerMode": 101, "modes": records, "verifiedFields": "version, scan, last snapshot, root, access, FDA, changes, capabilities and current duplicate activity"], options: [.sortedKeys])
        print(String(decoding: data, as: UTF8.self))
    }

    private static func previous(_ client: EbbClient) async throws -> (Status, ConnectionSnapshot) {
        async let status: Status = client.get("/status")
        async let health: Health = client.get("/health")
        async let activity: DuplicatesState = client.get("/duplicates/current")
        let values = try await (status, health, activity)
        return (values.0, metadata(values.1, values.2))
    }

    private static func legacy(_ client: EbbClient) async throws -> (Status, ConnectionSnapshot) {
        // The ordinary response reproduces an older server ignoring the opt-in query.
        let status: Status = try await client.get("/status")
        async let health: Health = client.get("/health")
        async let activity: DuplicatesState = client.get("/duplicates/current")
        return try await (status, metadata(health, activity))
    }

    private static func snapshot(_ client: EbbClient) async throws -> (Status, ConnectionSnapshot) {
        let status: Status = try await client.get("/status?connection=1")
        guard let metadata = status.connection else { throw URLError(.cannotDecodeContentData) }
        let ordinary = Status(version: status.version, scan: status.scan, last: status.last, defaultRoot: status.defaultRoot, fullDiskAccess: status.fullDiskAccess, access: status.access, askAvailable: status.askAvailable, sandboxed: status.sandboxed, changes: status.changes)
        return (ordinary, metadata)
    }

    private static func metadata(_ health: Health, _ state: DuplicatesState) -> ConnectionSnapshot {
        ConnectionSnapshot(capabilities: health.capabilities ?? [], duplicates: DuplicateActivity(running: state.running, stopped: state.stopped, progress: state.progress, error: state.error))
    }

    private static func verify(_ value: (Status, ConnectionSnapshot), expected: (Status, ConnectionSnapshot)) throws {
        guard value.0 == expected.0, value.1 == expected.1 else {
            var differences: [String] = []
            if value.0.version != expected.0.version { differences.append("version") }
            if value.0.scan != expected.0.scan { differences.append("scan") }
            if value.0.last != expected.0.last { differences.append("saved snapshot") }
            if value.0.defaultRoot != expected.0.defaultRoot { differences.append("root") }
            if value.0.fullDiskAccess != expected.0.fullDiskAccess { differences.append("FDA") }
            if value.0.access != expected.0.access { differences.append("access") }
            if value.0.askAvailable != expected.0.askAvailable { differences.append("ask availability") }
            if value.0.sandboxed != expected.0.sandboxed { differences.append("Demo mode") }
            if value.0.changes != expected.0.changes { differences.append("change journal") }
            if value.1.capabilities != expected.1.capabilities { differences.append("capabilities") }
            if value.1.duplicates != expected.1.duplicates { differences.append("duplicate activity") }
            throw NSError(domain: "ConnectionBenchmark", code: 1, userInfo: [NSLocalizedDescriptionKey: "The fixture changed or metadata differs: " + differences.joined(separator: ", ")])
        }
    }
}
