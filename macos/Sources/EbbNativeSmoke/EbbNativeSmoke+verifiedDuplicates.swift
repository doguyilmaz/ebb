import EbbCore
import Foundation

extension EbbNativeSmoke {
    static func searchFixtureDuplicates(_ client: EbbClient) async throws -> DuplicatesState {
        let _: DuplicatesState = try await client.post("/duplicates", body: DuplicatesRequest(minSize: 1 << 20))
        let deadline = Date().addingTimeInterval(30)
        var state: DuplicatesState = try await client.get("/duplicates")
        while state.running && Date() < deadline {
            try await Task.sleep(nanoseconds: 100_000_000)
            state = try await client.get("/duplicates")
        }
        try check(!state.running, "The fixture duplicate search did not finish")
        if let error = state.error, !error.isEmpty { throw failure(error) }
        return state
    }

    static func checkVerifiedDuplicateRemoval(client: EbbClient, root: URL, state: DuplicatesState) async throws {
        guard let result = state.result, result.verification == "stable-files-v1",
              let group = result.groups.first, group.copies.count > 1 else {
            throw failure("The duplicate fixture is missing checked content evidence")
        }
        try check(group.copies.count <= 8 && group.size <= 8 << 20, "The integration fixture exceeds its small-file budget")
        var originals: [String: Data] = [:]
        for copy in group.copies {
            let url = URL(fileURLWithPath: copy.path).resolvingSymlinksInPath()
            try check(url.path.hasPrefix(root.path + "/"), "Duplicate copy is outside the fixture")
            let size = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber
            try check((size?.uint64Value ?? .max) <= 8 << 20, "Duplicate fixture file is too large")
            originals[copy.path] = try Data(contentsOf: url)
        }
        let keep = group.copies[0].path
        let keptURL = URL(fileURLWithPath: keep)
        let extraPaths = Set(group.copies.dropFirst().map(\.path))
        let request = PlanRequest(source: "ui", duplicates: .init(resultTime: result.time, keepPaths: [keep]))
        let plan: Plan = try await client.post("/plans", body: request)
        try check(plan.needsApproval && Set(plan.items.map(\.path)) == extraPaths && plan.duplicateKeepPaths == [keep],
                  "Duplicate plan did not report the chosen keeper and its exact extra copies")
        let _: Plan = try await client.post("/plans/\(plan.id)/approve")
        let pending: Plan = try await client.post("/plans", body: request)
        let writer = try FileHandle(forWritingTo: keptURL)
        do { try writer.write(contentsOf: Data([9, 7, 5])); try writer.close() }
        catch { try? writer.close(); throw error }
        defer { try? originals[keep]?.write(to: keptURL) }
        do {
            let _: Plan = try await client.post("/plans/\(pending.id)/approve")
            throw failure("A review with an edited keeper was approved")
        } catch EbbClientError.http(status: 409, message: _, code: "duplicates-changed") {}
        let refused: PlanResult = try await client.post("/plans/\(plan.id)/execute")
        try check(refused.done == 0 && refused.refused == extraPaths.count && refused.failed == 0, "Edited kept copy did not protect its extras")
        for path in extraPaths {
            try check(try Data(contentsOf: URL(fileURLWithPath: path)) == originals[path], "An extra copy changed after the kept copy was edited")
        }
        try originals[keep]?.write(to: keptURL)
        let fresh = try await searchFixtureDuplicates(client)
        guard let checked = fresh.result, checked.groups.contains(where: { $0.copies.contains(where: { $0.path == keep }) }) else {
            throw failure("The restored duplicate fixture was not found again")
        }
        let retry: Plan = try await client.post("/plans", body: PlanRequest(source: "ui", duplicates: .init(resultTime: checked.time, keepPaths: [keep])))
        let _: Plan = try await client.post("/plans/\(retry.id)/approve")
        let removed: PlanResult = try await client.post("/plans/\(retry.id)/execute")
        try check(removed.done == extraPaths.count && removed.refused == 0 && removed.failed == 0, "Fresh verified duplicate removal failed")
        try check(FileManager.default.fileExists(atPath: keep), "The chosen copy was removed")
        for operation in removed.ops {
            try check(extraPaths.contains(operation.path) && operation.action == "trash", "Duplicate removal touched an unexpected location")
            let _: EmptyResponse = try await client.post("/ops/\(operation.id)/undo")
        }
        for (path, data) in originals {
            try check(try Data(contentsOf: URL(fileURLWithPath: path)) == data, "Duplicate undo did not restore the exact bytes")
        }
        print("ok    verified duplicate plan, changed-keep refusal, Trash and exact-byte undo")
    }
}
