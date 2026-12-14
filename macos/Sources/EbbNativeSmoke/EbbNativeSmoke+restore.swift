import EbbCore
import Foundation

extension EbbNativeSmoke {
    static func checkRestoreAttention(client: EbbClient, root: URL, scanRoot: String, path: String) async throws {
        let manager = FileManager.default
        let original = try Data(contentsOf: URL(fileURLWithPath: path))
        let state = root.appendingPathComponent(".local/state/ebb")
        let log = state.appendingPathComponent("oplog.jsonl")
        let logMode = try manager.attributesOfItem(atPath: log.path)[.posixPermissions] as? NSNumber
        let stateMode = try manager.attributesOfItem(atPath: state.path)[.posixPermissions] as? NSNumber
        guard let logMode, let stateMode else { throw failure("Fixture permissions unavailable") }
        defer {
            try? manager.setAttributes([.posixPermissions: stateMode], ofItemAtPath: state.path)
            try? manager.setAttributes([.posixPermissions: logMode], ofItemAtPath: log.path)
        }
        for receiptFailure in [true, false] {
            let plan: Plan = try await client.post("/plans", body: PlanRequest(paths: [path], source: "ui"))
            let _: Plan = try await client.post("/plans/\(plan.id)/approve")
            let cleaned = try await client.executePlan(plan.id)
            guard let op = cleaned.result.ops.first, cleaned.result.done == 1 else { throw failure("Restore attention fixture was not trashed") }
            try manager.setAttributes([.posixPermissions: receiptFailure ? NSNumber(value: 0o400) : NSNumber(value: 0o500)], ofItemAtPath: receiptFailure ? log.path : state.path)
            let outcome = try await client.restoreOperation(op, requireReviewedReceipt: receiptFailure)
            guard case .needsAttention(let restored) = outcome else { throw failure("Completed restore followup was not retained") }
            try check(restored.receiptSaved == !receiptFailure && restored.needsScan == !receiptFailure, "Restore followup flags are wrong")
            try check(try Data(contentsOf: URL(fileURLWithPath: path)) == original, "Restore followup changed original bytes")
            try manager.setAttributes([.posixPermissions: stateMode], ofItemAtPath: state.path)
            try manager.setAttributes([.posixPermissions: logMode], ofItemAtPath: log.path)
            let ops: OpsResponse = try await client.get("/ops")
            try check(ops.ops.contains { $0.id == restored.operation.id && $0.result == "done" }, "Completed restore vanished from session history")
        }
        let _: ScanState = try await client.post("/scans", body: ScanRequest(root: scanRoot, full: true))
        _ = try await waitForScan(client)
        print("ok    completed restore survives receipt/scan-save failures, exact bytes and temporary history")
    }
}
