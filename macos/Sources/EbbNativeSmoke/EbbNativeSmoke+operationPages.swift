import EbbCore
import Foundation

extension EbbNativeSmoke {
    static func checkOperationPages(client: EbbClient, root: URL) async throws {
        let health: Health = try await client.get("/health")
        try check(health.capabilities?.contains("operation-pages-v1") == true, "Packaged engine has no operation paging capability")
        let log = root.appendingPathComponent(".local/state/ebb/oplog.jsonl")
        let handle = try FileHandle(forWritingTo: log); defer { try? handle.close() }
        func append(_ ids: [String]) throws {
            var data = Data()
            for id in ids {
                let op = EbbCore.Operation(id: id, planId: "history-fixture", path: root.appendingPathComponent("History fixture/\(id)").path, action: "command", time: "2026-11-14T12:00:00Z", result: "done")
                data.append(try JSONEncoder().encode(op)); data.append(10)
            }
            try handle.seekToEnd(); try handle.write(contentsOf: data)
        }
        try append((0..<1055).map { "history-fixture-\($0)" })
        let reference: OpsResponse = try await client.get("/ops?limit=5000")
        var page: OperationPageResponse = try await client.get("/ops/page?limit=250")
        try append(["history-fixture-later"])
        var ids: [String] = [], cursors = Set<String>()
        while true {
            ids += page.ops.map(\.id)
            guard let cursor = page.nextCursor, !cursor.isEmpty else { break }
            try check(cursors.insert(cursor).inserted, "Operation cursor repeated")
            var query = URLComponents(); query.path = "/ops/page"; query.queryItems = [.init(name: "limit", value: "250"), .init(name: "cursor", value: cursor)]
            page = try await client.get(query.string!)
        }
        try check(ids == reference.ops.map(\.id), "Paged history lost, duplicated or shifted receipts")
        try check(ids.count > 1055 && !ids.contains("history-fixture-later"), "Operation history did not retain its captured head")
        let fresh: OperationPageResponse = try await client.get("/ops/page?limit=1")
        try check(fresh.ops.first?.id == "history-fixture-later", "History refresh missed the later append")
        print("ok    native operation pages reach beyond 500, merge temporary receipts and keep their head across appends")
    }
}
