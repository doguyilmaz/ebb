import EbbCore
import EbbRuntime
import Darwin
import Foundation

@main
struct EbbNativeSmoke {
    static func main() async {
        do {
            if CommandLine.arguments.contains("--app-observation") {
                try await checkAppObservation()
                return
            }
            if CommandLine.arguments.contains("--spotlight-folder") {
                try await checkSpotlightFolderRequest()
                return
            }
            if CommandLine.arguments.contains("--system-activity") {
                try await checkSystemActivity()
                return
            }
            if CommandLine.arguments.contains("--memory-pressure") {
                try checkMemoryPressure()
                return
            }
            if CommandLine.arguments.contains("--engine-ownership") {
                try await checkConcurrentEngineLaunches(environment: ProcessInfo.processInfo.environment)
                return
            }
            try await run()
        } catch {
            FileHandle.standardError.write(Data("native smoke failed: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }

    private static func run() async throws {
        let env = ProcessInfo.processInfo.environment
        guard env["EBB_SANDBOX"] == "1", let home = env["EBB_HOME"],
              let rawPort = env["EBB_PORT"], let port = Int(rawPort), (1...65535).contains(port) else {
            throw failure("A separate EBB_HOME, EBB_SANDBOX=1 and EBB_PORT are required")
        }
        let root = URL(fileURLWithPath: home).resolvingSymlinksInPath()
        let temporaryRoots = [FileManager.default.temporaryDirectory, URL(fileURLWithPath: "/private/tmp", isDirectory: true)]
        try check(temporaryRoots.contains { root.path.hasPrefix($0.resolvingSymlinksInPath().path + "/") },
                  "The fixture must be in a temporary directory")
        let fixture = await EngineLauncher(environment: env)
        let client = try await fixture.connect()
        let reused = await fixture.ownership
        try check(reused == .reusedExisting, "Fixture engine was not discovered")
        var status: Status = try await client.get("/status")
        try check(status.sandboxed, "Refusing to test a live engine")
        try check(URL(fileURLWithPath: status.defaultRoot).resolvingSymlinksInPath() == root, "Engine root is not the fixture")
        print("ok    sandbox connection and authentication")
        let connectionStatus: Status = try await client.get("/status?connection=1")
        let connectionHealth: Health = try await client.get("/health")
        let connectionActivity: DuplicatesState = try await client.get("/duplicates/current")
        try check(connectionStatus.connection?.capabilities == connectionHealth.capabilities, "Connection status lost feature discovery")
        try check(connectionStatus.connection?.duplicates.state == connectionActivity, "Connection status differs from current activity")
        try check(status.connection == nil, "Ordinary status unexpectedly carries connection metadata")
        print("ok    opt-in connection snapshot, matching capabilities/activity and unchanged ordinary status")
        let launcher = await EngineLauncher(environment: env)
        let discovered = try await launcher.connect()
        let ownership = await launcher.ownership
        try check(ownership == .reusedExisting, "The launcher did not reuse the fixture server")
        let _: Status = try await discovered.get("/status")
        await launcher.stop()
        let _: Status = try await client.get("/status")
        print("ok    process discovery and leaving an existing engine running")

        try await checkDirectAppInspection(client: client, root: root)

        let unusual = root.appendingPathComponent("Documents/A+B & notes", isDirectory: true)
        try FileManager.default.createDirectory(at: unusual, withIntermediateDirectories: true)
        try Data(repeating: 7, count: 2 << 20).write(to: unusual.appendingPathComponent("report#1.bin"))
        try prepareSourceFlowFixture(root)
        let _: ScanState = try await client.post("/scans", body: ScanRequest(root: home, full: true))
        status = try await waitForScan(client)
        try check((status.last?.files ?? 0) > 0, "The scan did not return files")
        guard let scanRoot = status.last?.root else { throw failure("The recorded scan root is missing") }
        print("ok    native scan request and completed status")

        let findings: FindingsResponse = try await client.get("/findings")
        try check(!findings.findings.isEmpty, "The fixture should have findings")
        try await checkFindingReview(client: client, findings: findings.findings)
        let _: StorageBreakdown = try await client.get("/volume")
        let apps: AppsResponse = try await client.get("/apps")
        try check(apps.apps.contains { $0.bundleId == "com.example.Sketchpad" }, "The fixture app is missing")
        let history: HistoryResponse = try await client.get("/history")
        try check(!history.snapshots.isEmpty, "The finished scan was not saved")
        var query = URLComponents()
        query.path = "/children"
        query.queryItems = [URLQueryItem(name: "path", value: unusual.path)]
        query.percentEncodedQuery = query.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        let children: ChildrenResponse = try await client.get(query.string!)
        let recordedFolder = URL(fileURLWithPath: children.path, isDirectory: true).resolvingSymlinksInPath()
        try check(recordedFolder == unusual.resolvingSymlinksInPath(), "The folder listing points outside the fixture location")
        guard let report = children.items.first(where: { $0.name == "report#1.bin" }) else {
            throw failure("Special characters did not survive the request")
        }
        query.path = "/directory"
        let live: DirectoryResponse = try await client.get(query.string!)
        try check(live.items.contains { $0.path == report.path && $0.bytes == report.bytes } &&
                  live.matched == live.total && !live.truncated, "Live listing lost file metadata or counts")
        print("ok    findings, volume, apps, history and escaped folder requests")

        let tree: DiskSlice = try await client.get("/tree?depth=4&maxNodes=250&minShare=0.005")
        try check(tree.root != nil, "The explorer chart is missing")
        let _: AgeDistribution = try await client.get("/ages")
        try await checkSourceFlows(client,status:status,root:root)
        let _: PackageInventory = try await client.get("/packages")
        let _: [CleanupPreset] = try await client.get("/presets")
        let files: FilesResponse = try await client.get("/files?minSize=1048576&olderThanDays=0&limit=2000")
        try check(!files.items.isEmpty, "The files view is missing fixture files")
        let search: SearchResponse = try await client.get("/search?q=report&limit=30")
        try check(search.items.contains { $0.path.hasSuffix("report#1.bin") }, "File search missed the fixture")
        var explain = URLComponents()
        explain.path = "/explain"
        explain.queryItems = [URLQueryItem(name: "path", value: unusual.path)]
        explain.percentEncodedQuery = explain.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        let details: PathExplanation = try await client.get(explain.string!)
        try check(details.item.path == children.path, "Path details returned a different recorded folder")
        let key = "path:" + children.path
        let _: EmptyResponse = try await client.post("/notes", body: ["key": key, "text": "Native smoke note"])
        let notes: [String: String] = try await client.get("/notes")
        try check(notes[key] == "Native smoke note", "The note was not saved")
        let _: EmptyResponse = try await client.post("/notes", body: ["key": key, "text": ""])
        let _: WebAccess = try await client.get("/web")
        let _: DaemonState = try await client.get("/daemon")
        let _: [MountedDisk] = try await client.get("/volumes")
        if history.snapshots.count > 1 { let _: DiffResponse = try await client.get("/history/diff") }
        print("ok    native charts, sources, packages, file search, details, notes, history diff and service settings")

        let fixtureInstaller = root.appendingPathComponent("Downloads/Setup-2.3.dmg").resolvingSymlinksInPath()
        guard let installer = findings.findings.first(where: { $0.ruleId == "installers" })?.targets.first(where: {
            URL(fileURLWithPath: $0.path).resolvingSymlinksInPath() == fixtureInstaller
        })?.path else { throw failure("The scanned installer fixture is missing") }
        let plan: Plan = try await client.post("/plans", body: PlanRequest(paths: [installer], source: "ui"))
        try check(plan.items.map(\.path) == [installer] && plan.items.allSatisfy { $0.blocked == nil },
                  "The installer review did not accept the recorded target")
        try check(plan.needsApproval, "Personal files must need approval")
        try check(FileManager.default.fileExists(atPath: installer), "Planning changed the fixture")
        do {
            let _: PlanResult = try await client.post("/plans/\(plan.id)/execute")
            throw failure("An unapproved personal-file plan ran")
        } catch EbbClientError.http(let status, _, let code) {
            try check(status == 409 && code == "needs-approval", "The approval error code was lost")
        }
        let _: Plan = try await client.post("/plans/\(plan.id)/approve")
        let result: PlanResult = try await client.post("/plans/\(plan.id)/execute")
        try check(result.done == 1 && !FileManager.default.fileExists(atPath: installer), "Approved cleanup did not move the file")
        let ops: OpsResponse = try await client.get("/ops")
        guard let operation = ops.ops.first(where: { $0.planId == plan.id && $0.action == "trash" }) else {
            throw failure("Cleanup did not write its operation")
        }
        let _: EmptyResponse = try await client.post("/ops/\(operation.id)/undo")
        try check(FileManager.default.fileExists(atPath: installer), "Undo did not restore the file")
        print("ok    plan, approval boundary, Trash, operation log and undo")
        try await checkRestoreAttention(client: client, root: root, scanRoot: scanRoot, path: installer)

        try await checkReviewLifecycle(client: client, path: installer)
        try await checkPartialExecution(client: client, root: root, scanRoot: scanRoot, paths: [installer, report.path])

        try await checkAppDataRemoval(client: client, apps: apps.apps, root: root)

        let duplicates = try await searchFixtureDuplicates(client)
        try check(!duplicates.running && !(duplicates.result?.groups.isEmpty ?? true), "Duplicate search did not return the fixture copies")
        try await checkVerifiedDuplicateRemoval(client: client, root: root, state: duplicates)
        let settings: Settings = try await client.get("/settings")
        let _: Settings = try await client.post("/settings", body: settings)
        let _: PendingPlans = try await client.get("/plans")
        print("ok    duplicate search, settings and empty pending-plan arrays")
        try await checkOperationPages(client: client, root: root)

        let stream = try await client.events()
        let name = try await withThrowingTaskGroup(of: String.self) { group in
            group.addTask {
                for try await event in stream { return event.name }
                throw failure("The event stream ended without hello")
            }
            group.addTask {
                try await Task.sleep(nanoseconds: 5_000_000_000)
                throw failure("The event stream did not answer")
            }
            let name = try await group.next()!
            group.cancelAll()
            return name
        }
        try check(name == "hello", "The event stream did not send hello")
        await stream.close()
        print("ok    authenticated live event stream and cancellation")
        try await checkConcurrentEngineLaunches(environment: env)
        print("all native integration checks passed")
    }

    private static func checkAppDataRemoval(client: EbbClient, apps: [InstalledApp], root: URL) async throws {
        guard let app = apps.first(where: { $0.bundleId == "com.example.Sketchpad" }),
              let target = app.leftovers.first(where: { $0.path.contains("/Library/Preferences/") && !app.sharedPaths.contains($0.path) }) else {
            throw failure("The app-data reset fixture is missing")
        }
        let url = URL(fileURLWithPath: target.path).resolvingSymlinksInPath()
        try check(url.path.hasPrefix(root.path + "/"), "App data is outside the fixture")
        let original = try Data(contentsOf: url)
        let plan: Plan = try await client.post("/plans", body: PlanRequest(app: app.path, appPaths: [target.path], source: "native-app-reset"))
        try check(plan.items.map(\.path) == [target.path], "App reset selected more than the requested data")
        let _: Plan = try await client.post("/plans/\(plan.id)/approve")
        let result: PlanResult = try await client.post("/plans/\(plan.id)/execute")
        try check(result.done == 1 && result.failed == 0 && result.refused == 0, "App data did not move to Trash")
        try check(!FileManager.default.fileExists(atPath: target.path), "App data is still at its original location")
        try check(FileManager.default.fileExists(atPath: app.path), "App reset removed the application bundle")
        for other in app.leftovers where other.path != target.path {
            try check(FileManager.default.fileExists(atPath: other.path), "App reset changed an unselected location")
        }
        guard let operation = result.ops.first(where: { $0.path == target.path && $0.action == "trash" }) else {
            throw failure("App reset did not record its Trash operation")
        }
        let _: EmptyResponse = try await client.post("/ops/\(operation.id)/undo")
        try check(try Data(contentsOf: url) == original, "App-data undo did not restore the original contents")
        print("ok    app-data-only Trash and undo preserve the bundle and unselected locations")
    }

    static func waitForScan(_ client: EbbClient) async throws -> Status {
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline {
            let status: Status = try await client.get("/status")
            if !status.scan.running {
                if let error = status.scan.error, !error.isEmpty { throw failure(error) }
                return status
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        throw failure("The fixture scan did not finish")
    }

    static func check(_ condition: Bool, _ message: String) throws {
        if !condition { throw failure(message) }
    }

    static func failure(_ message: String) -> NSError {
        NSError(domain: "EbbNativeSmoke", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
