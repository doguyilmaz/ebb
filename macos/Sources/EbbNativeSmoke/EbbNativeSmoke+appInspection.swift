import EbbCore
import Foundation

extension EbbNativeSmoke {
    static func checkDirectAppInspection(client: EbbClient, root: URL) async throws {
        let initial: Status = try await client.get("/status")
        try check(initial.last == nil, "Direct app check must start without a disk scan")
        let catalogue = try await client.applicationCatalogue()
        guard let app = catalogue.apps.first(where: { $0.bundleId == "com.example.Sketchpad" }) else { throw failure("Live fixture app metadata is missing") }
        let request = ApplicationInspectionRequest(path: app.path)
        _ = try await client.startApplicationInspection(request)
        let inspection = try await client.waitForApplicationInspection(id: request.id)
        guard inspection.state == "ready", let report = inspection.report,
              let expiry = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(inspection.expires)) ?? (try? Date.ISO8601FormatStyle().parse(inspection.expires)), expiry > Date(),
              let data = report.locations.first(where: { $0.role == "data" && $0.path.contains("/Library/Preferences/") && $0.canSelectForRemoval }) else { throw failure("Native app inspection decoding, expiry or measured data is missing") }
        try check(report.application.path == app.path, "Inspection changed its application identity")
        let url = URL(fileURLWithPath: data.path).resolvingSymlinksInPath()
        try check(url.path.hasPrefix(root.path + "/"), "Direct app data must remain inside the fixture")
        let original = try Data(contentsOf: url)
        let plan: Plan = try await client.post("/plans", body: PlanRequest(app: app.path, appPaths: [data.path], appInspection: request.id, source: "native-app-reset"))
        try check(plan.needsApproval && plan.items.map(\.path) == [data.path], "Private reset lost its explicit exact selection")
        let _: Plan = try await client.post("/plans/\(plan.id)/approve")
        let outcome = try await client.executePlan(plan.id)
        try check(outcome.result.done == 1 && FileManager.default.fileExists(atPath: app.path) && !FileManager.default.fileExists(atPath: data.path), "Direct reset did not preserve its bundle")
        guard let operation = outcome.result.ops.first else { throw failure("Direct app receipt is missing") }
        _ = try await client.restoreOperation(operation)
        try check(try Data(contentsOf: url) == original, "Direct reset undo changed the fixture data")
        let final: Status = try await client.get("/status")
        try check(final.last == nil && !final.scan.running, "Direct native app review created a global disk scan")
        _ = try await client.cancelApplicationInspection(id: request.id)
        print("ok    native live catalogue, real inspection decoding/expiry, private reset and undo without a disk scan")
    }
}
