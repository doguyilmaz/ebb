import EbbCore
import Foundation

extension EbbNativeSmoke {
    static func checkPartialExecution(client: EbbClient, root: URL, scanRoot: String, paths: [String]) async throws {
        let manager = FileManager.default
        let originals = try Dictionary(uniqueKeysWithValues: paths.map { ($0, try Data(contentsOf: URL(fileURLWithPath: $0))) })
        let state = root.appendingPathComponent(".local/state/ebb")
        let log = state.appendingPathComponent("oplog.jsonl")
        let retained = state.appendingPathComponent("oplog-smoke-retained.jsonl")
        try check(!manager.fileExists(atPath: retained.path), "A previous fixture log backup exists")
        try manager.moveItem(at: log, to: retained)
        var moved: EbbCore.Operation?
        defer {
            if let op = moved, let trash = op.trashUrl, manager.fileExists(atPath: trash), !manager.fileExists(atPath: op.path) {
                try? manager.moveItem(atPath: trash, toPath: op.path)
            }
            try? manager.removeItem(at: log)
            try? manager.moveItem(at: retained, to: log)
        }
        try manager.createDirectory(at: log, withIntermediateDirectories: false)
        let plan: Plan = try await client.post("/plans", body: PlanRequest(paths: paths, source: "ui"))
        let blocked = plan.items.compactMap(\.blocked)
        try check(Set(plan.items.map(\.path)) == Set(paths) && blocked.isEmpty,
                  "Partial execution fixture could not prepare both recorded items: \(blocked.joined(separator: ", "))")
        let _: Plan = try await client.post("/plans/\(plan.id)/approve")
        let outcome = try await client.executePlan(plan.id)
        guard case let .needsAttention(result, status, _) = outcome, let op = result.ops.first else {
            throw failure("The real execution failure lost its receipt")
        }
        moved = op
        try check(status == 500 && result.done == 1 && result.unprocessed == 1 && result.ops.count == 1,
                  "Partial execution returned HTTP \(status), \(result.done) done, \(result.unprocessed) unprocessed and \(result.ops.count) receipts")
        try check(op.logError != nil && op.trashIdentity != nil && paths.contains(op.path), "The unsaved Trash action lost its recovery information")
        guard let trash = op.trashUrl else { throw failure("No Trash location survived the log failure") }
        try check(try Data(contentsOf: URL(fileURLWithPath: trash)) == originals[op.path], "The completed Trash action changed file bytes")
        for path in paths where path != op.path {
            try check(try Data(contentsOf: URL(fileURLWithPath: path)) == originals[path], "An unprocessed file changed")
        }
        do { _ = try await client.executePlan(plan.id); throw failure("Partial execution was replayed") }
        catch EbbClientError.http(let status, _, let code) {
            try check(status == 409 && code == "plan-finished", "Partial execution lost its replay refusal")
        }
        // This intentionally unsaved receipt has no history-based Undo. Only
        // the smoke's generated files are restored directly from its receipt.
        try manager.moveItem(atPath: trash, toPath: op.path)
        moved = nil
        for path in paths { try check(try Data(contentsOf: URL(fileURLWithPath: path)) == originals[path], "Fixture restoration changed bytes") }
        let _: ScanState = try await client.post("/scans", body: ScanRequest(root: scanRoot, full: true))
        _ = try await waitForScan(client)
        print("ok    partial execution preserves its unsaved Trash receipt, pending file and replay refusal")
    }
}
