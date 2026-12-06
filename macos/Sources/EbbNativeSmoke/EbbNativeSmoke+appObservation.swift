import EbbCore
import Foundation

extension EbbNativeSmoke {
    static func checkAppObservation() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["EBB_SANDBOX"] == "1", let home = environment["EBB_HOME"],
              let rawPort = environment["EBB_PORT"], let port = Int(rawPort), (1...65535).contains(port) else {
            throw failure("A separate owned EBB_HOME, EBB_SANDBOX=1 and EBB_PORT are required")
        }
        // Preserve the helper's configured spelling for API identity. Foundation
        // can resolve /private/var to /var; use resolution only for the boundary.
        let root = URL(fileURLWithPath: home)
        let resolvedRoot = root.resolvingSymlinksInPath()
        let temporary = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path
        try check(resolvedRoot.path.hasPrefix(temporary + "/") || resolvedRoot.path.hasPrefix("/private/tmp/"), "The observation fixture must be in a temporary directory")
        let token = try String(contentsOf: root.appendingPathComponent(".local/state/ebb/ui-token"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:\(port)/api/v1")!, token: token)
        let status: Status = try await client.get("/status")
        try check(status.sandboxed && URL(fileURLWithPath: status.defaultRoot).resolvingSymlinksInPath() == resolvedRoot && status.last == nil && !status.scan.running, "Refusing a live or previously scanned fixture")
        let health: Health = try await client.get("/health")
        try check(health.capabilities?.contains("app-observation-review-v1") == true, "Helper lacks the native observation-review capability")

        let nonce = UUID().uuidString.lowercased(), identifier = "org.example.ebbNativeObservation." + nonce
        let app = root.appendingPathComponent("Applications/Native Observation \(nonce).app")
        let info = app.appendingPathComponent("Contents/Info.plist")
        try FileManager.default.createDirectory(at: info.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": identifier, "CFBundleName": "Native Observation Fixture", "CFBundleShortVersionString": "1.0.0"], format: .xml, options: 0).write(to: info)
        let data = root.appendingPathComponent("Library/Preferences/\(identifier).plist")
        try FileManager.default.createDirectory(at: data.deletingLastPathComponent(), withIntermediateDirectories: true)
        let expected = Data(repeating: 0x6b, count: 1024)
        try expected.write(to: data)
        let request = ApplicationPresenceRequest()
        do {
            let initial = try await client.startApplicationPresence(request)
            try check(initial.id == request.id && initial.state == "watching" && initial.checked != nil && initial.candidates.isEmpty, "Native observation did not establish its owned baseline")
            let trash = root.appendingPathComponent(".Trash")
            try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
            let original = trash.appendingPathComponent("original-\(nonce).app")
            try FileManager.default.moveItem(at: app, to: original)
            let changed = try await client.refreshApplicationPresence(id: request.id)
            guard changed.state == "watching", let candidate = changed.candidates.first(where: { $0.application.path == app.path }), candidate.state == "missing" else {
                let diagnostic = String(decoding: try JSONEncoder().encode(changed).prefix(8192), as: UTF8.self)
                throw failure("Native candidate decoding or scoped disappearance is missing; expected " + app.path + "; observed " + diagnostic)
            }
            let renewed = try await client.keepApplicationPresenceAlive(id: request.id)
            let current = try await client.applicationPresence(id: request.id)
            try check(renewed.candidates.map(\.id) == current.candidates.map(\.id) && current.candidates.contains(where: { $0.id == candidate.id }), "Native keepalive lost its observation")
            let selected = ApplicationPresenceSelection(session: request.id, candidate: candidate.id)
            let inspectionRequest = ApplicationInspectionRequest(presence: selected)
            _ = try await client.startApplicationInspection(inspectionRequest)
            let inspection = try await client.waitForApplicationInspection(id: inspectionRequest.id)
            guard inspection.state == "ready", inspection.path == app.path, let report = inspection.report,
                  report.applicationMissing, report.locations.allSatisfy({ $0.role == "data" }),
                  report.locations.contains(where: { $0.path == data.path && $0.canSelectForRemoval && ($0.bytes ?? 0) > 0 }) else { throw failure("Native absent-app report lost fresh data or included the missing app") }
            let plan: Plan = try await client.post("/plans", body: PlanRequest(app: app.path, appPaths: [data.path], appInspection: inspectionRequest.id, source: "native-absent-smoke"))
            try check(plan.needsApproval && plan.items.map(\.path) == [data.path], "Native leftover review lost its exact approval boundary")
            do {
                let _: PlanResult = try await client.post("/plans/\(plan.id)/execute")
                throw failure("Native leftover data bypassed approval")
            } catch EbbClientError.http(let status, _, let code) {
                try check(status == 409 && code == "needs-approval", "Native approval refusal lost its error code")
            }
            let _: Plan = try await client.post("/plans/\(plan.id)/approve")
            let result = try await client.executePlan(plan.id)
            try check(result.result.done == 1 && FileManager.default.fileExists(atPath: original.path) && !FileManager.default.fileExists(atPath: data.path), "Native data-only Trash changed the wrong item")
            guard let operation = result.result.ops.first else { throw failure("Native absent-app receipt is missing") }
            _ = try await client.restoreOperation(operation)
            try check(try Data(contentsOf: data) == expected, "Native leftover Undo changed the owned bytes")
            let nextRequest = ApplicationInspectionRequest(presence: selected)
            _ = try await client.startApplicationInspection(nextRequest)
            _ = try await client.waitForApplicationInspection(id: nextRequest.id)
            let dismissed = try await client.dismissApplicationPresence(id: request.id, candidate: candidate.id)
            try check(dismissed.candidates.isEmpty, "Native dismissal kept the observation")
            do {
                _ = try await client.cancelApplicationInspection(id: nextRequest.id)
                throw failure("Dismissed native inspection unexpectedly retained its report")
            } catch EbbClientError.http(let status, _, let code) {
                try check(status == 410 && code == "app-inspection-expired", "Native inspector retirement lost its already-gone error code")
            }
            try await client.stopApplicationPresence(id: request.id)
            let final: Status = try await client.get("/status")
            try check(final.last == nil && !final.scan.running && Data(contentsOf: data) == expected, "Native observation changed data or invented a global scan")
            print("ok    Swift observation models/client, real native absence, missing bundle excluded, exact approval/Trash/Undo and dismissed-owner error decoding")
        } catch {
            try? await client.stopApplicationPresence(id: request.id)
            throw error
        }
    }
}
