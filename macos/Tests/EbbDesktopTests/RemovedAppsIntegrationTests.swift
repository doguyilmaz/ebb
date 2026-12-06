import Combine
import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class RemovedAppsIntegrationTests: XCTestCase {
    func testNativeWatchInspectionReviewedTrashAndUndoAgainstOwnedHelper() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["EBB_OBSERVATION_STORE_PROBE"] == "1" else {
            throw XCTSkip("Run scripts/native-absent-store-smoke.py with an owned helper")
        }
        guard environment["EBB_SANDBOX"] == "1", let home = environment["EBB_HOME"],
              let rawPort = environment["EBB_PORT"], let port = Int(rawPort), (1...65535).contains(port) else {
            XCTFail("An owned sandbox home and port are required"); return
        }
        let root = URL(fileURLWithPath: home), resolved = root.resolvingSymlinksInPath()
        let temporary = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path
        let sharedTemporary = URL(fileURLWithPath: "/private/tmp").resolvingSymlinksInPath().path
        guard resolved.path.hasPrefix(temporary + "/") || resolved.path.hasPrefix(sharedTemporary + "/") else {
            XCTFail("Refusing a non-temporary fixture"); return
        }
        let token = try String(contentsOf: root.appendingPathComponent(".local/state/ebb/ui-token"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/api/v1")), token: token)
        let status: Status = try await client.get("/status?connection=1")
        guard status.sandboxed, URL(fileURLWithPath: status.defaultRoot).resolvingSymlinksInPath() == resolved,
              status.last == nil, !status.scan.running else { XCTFail("Refusing a live or scanned helper"); return }
        let health: Health = try await client.get("/health")
        guard health.capabilities?.contains("app-observation-review-v1") == true else { XCTFail("Helper lacks observation reviews"); return }

        let identifier = "org.example.ebbStoreObservation." + UUID().uuidString.lowercased()
        let app = root.appendingPathComponent("Applications/Native Store Observation.app")
        let info = app.appendingPathComponent("Contents/Info.plist")
        for path in ["Applications", "Desktop", "Downloads", "Library/Preferences", "Library/LaunchAgents", ".Trash"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(path), withIntermediateDirectories: true)
        }
        try FileManager.default.createDirectory(at: info.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": identifier, "CFBundleName": "Native Store Observation", "CFBundleShortVersionString": "1.0.0"], format: .xml, options: 0).write(to: info)
        let data = root.appendingPathComponent("Library/Preferences/\(identifier).plist"), expected = Data(repeating: 0x71, count: 1024)
        try expected.write(to: data)
        let history = root.appendingPathComponent("Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments/\(identifier).sfl3")
        let historyBytes = Data("owned recent-document list".utf8)
        try FileManager.default.createDirectory(at: history.deletingLastPathComponent(), withIntermediateDirectories: true)
        try historyBytes.write(to: history)
        let worker = app.appendingPathComponent("Contents/MacOS/OwnedWorker")
        try FileManager.default.createDirectory(at: worker.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("owned executable fixture".utf8).write(to: worker)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: worker.path)
        let helperLabel = "\(identifier).worker"
        let helperPlist = root.appendingPathComponent("Library/LaunchAgents/old-worker.plist")
        let helperBytes = try PropertyListSerialization.data(fromPropertyList: ["Label": helperLabel,
            "ProgramArguments": [worker.path, "--private-fixture-argument"]], format: .binary, options: 0)
        try helperBytes.write(to: helperPlist)

        let suite = "ebb-observation-restart-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let watch = RemovedAppsState(), store = EbbStore(removedApps: watch, appObservationDefaults: defaults)
        store.engineCapabilities = Set(health.capabilities ?? [])
        store.supportsReviewLifecycle = store.engineCapabilities.contains("review-lifecycle-v1")
        store.connection = .ready(client)
        addTeardownBlock { await store.stop() }
        let started = expectation(description: "Owned baseline accepted")
        let baseline = watch.$phase.sink { if $0 == .watching { started.fulfill() } }
        store.busyAction = "Owned foreground preparation"
        XCTAssertTrue(store.canEnableApplicationObservation)
        store.startApplicationObservationOnEveryLaunch()
        XCTAssertTrue(store.startsAppWatchOnLaunch)
        XCTAssertEqual(watch.phase, .off)
        XCTAssertNil(watch.session)
        // The published idle checkpoint precedes busyAction's stored update.
        store.busyAction = nil
        await fulfillment(of: [started], timeout: 15); baseline.cancel()
        XCTAssertEqual(watch.phase, .watching)
        let session = try XCTUnwrap(watch.session)
        XCTAssertTrue(session.candidates.isEmpty)
        XCTAssertTrue(session.locations.contains(root.appendingPathComponent("Applications").path))

        let missing = expectation(description: "Native FSEvents publishes scoped disappearance")
        let changes = watch.$listing.sink { if $0.contains(where: { $0.application.path == app.path && $0.candidate.state == "missing" }) { missing.fulfill() } }
        let original = root.appendingPathComponent(".Trash/Original.app")
        try FileManager.default.moveItem(at: app, to: original)
        await fulfillment(of: [missing], timeout: 15); changes.cancel()
        XCTAssertFalse(watch.listing.isEmpty, "Watch diagnostics: phase=\(watch.phase), operation=\(String(describing: watch.operation)), mayRead=\(store.applicationObservationMayRead), gate=\(store.observationReadiness.isEligible), waiting=\(watch.waitingForTask), details=\(watch.watchDetails ?? "none"), session=\(watch.session?.state ?? "none")")
        let candidate = try XCTUnwrap(watch.listing.first { $0.application.path == app.path })
        XCTAssertTrue(candidate.canCheck)
        XCTAssertEqual(store.section, .overview, "The watch must work without an Apps page")

        let inspected = expectation(description: "Real foreground inspector is ready")
        let inspection = store.appInspection.$phase.sink { if $0.ready != nil { inspected.fulfill() } }
        store.inspectRemovedApplication(candidate)
        await fulfillment(of: [inspected], timeout: 20); inspection.cancel()
        let ready = try XCTUnwrap(store.appInspection.phase.ready)
        XCTAssertTrue(ready.report.applicationMissing)
        XCTAssertTrue(ready.report.locations.allSatisfy { $0.role == "data" })
        XCTAssertTrue(ready.inventory.removablePaths.contains(data.path))
        let kept = AppKeptFilesPresentation(report: ready.report, query: helperLabel)
        let helper = try XCTUnwrap(kept.visible.first { $0.path == helperPlist.path })
        XCTAssertEqual(helper.launchAgent?.target, worker.path)
        XCTAssertEqual(helper.launchAgent?.match, "verified-earlier")
        XCTAssertNotNil(helper.launchAgent?.observedAt)
        XCTAssertEqual(helper.launchAgent?.registration, "unverified")
        XCTAssertFalse(helper.canSelectForRemoval)
        XCTAssertEqual(kept.node(for: helper).evidence.serviceLabel, helperLabel)
        XCTAssertFalse(ready.inventory.removablePaths.contains(helperPlist.path))
        XCTAssertTrue(store.appInspection.selected.isEmpty, "No absent-app data is preselected")
        let revision = try XCTUnwrap(ready.report.locations.first { $0.path == data.path }?.observationRevision)
        let historyRecord = try XCTUnwrap(ready.report.locations.first { $0.path == history.path })
        XCTAssertEqual(historyRecord.relation, "recent-documents")
        XCTAssertFalse(historyRecord.canSelectForRemoval)
        XCTAssertTrue(AppSelectionPreset.recentDocuments.paths(in: ready.inventory).isEmpty)
        let routine = AppSelectionPreset.data.paths(in: ready.inventory)
        XCTAssertEqual(routine, [data.path])
        store.appInspection.selected = routine
        store.inspectRemovedApplication(candidate, force: true)
        let refreshed = expectation(description: "Real recheck recognises the selected preference")
        let refresh = store.appInspection.$phase.sink { phase in
            if let latest = phase.ready, latest.id != ready.id { refreshed.fulfill() }
        }
        await fulfillment(of: [refreshed], timeout: 20); refresh.cancel()
        let latest = try XCTUnwrap(store.appInspection.phase.ready)
        XCTAssertNotEqual(latest.id, ready.id)
        XCTAssertEqual(latest.report.locations.first { $0.path == data.path }?.observationRevision, revision)
        XCTAssertEqual(store.appInspection.selected, [data.path])
        await store.plan(PlanRequest(app: app.path, appPaths: store.appInspection.selected.sorted(), appInspection: latest.id, source: "native-left-behind"))
        XCTAssertNil(store.error)
        let plan = try XCTUnwrap(store.reviewPlan)
        XCTAssertTrue(plan.needsApproval)
        XCTAssertEqual(plan.items.map(\.path), [data.path])
        XCTAssertTrue(plan.items.allSatisfy { $0.blocked == nil || $0.blocked == "" }, "Initial review unexpectedly kept the generated preference: \(plan.items.map { $0.blocked ?? "" })")
        store.reviewPlan = nil
        await store.refreshReviews()
        let saved = try XCTUnwrap(store.reviews.first { $0.id == plan.id })
        await store.openReview(saved)
        let reopened = try XCTUnwrap(store.reviewPlan)
        XCTAssertFalse(store.reviewOnly)
        XCTAssertEqual(reopened.items.map(\.path), [data.path])
        do {
            let _: PlanResult = try await client.post("/plans/\(plan.id)/execute")
            XCTFail("An unapproved review executed")
        } catch EbbClientError.http(let status, _, let code) {
            XCTAssertEqual(status, 409); XCTAssertEqual(code, "needs-approval")
        }
        let executed = try await store.execute(reopened, approveOnly: store.reviewOnly)
        let outcome = try XCTUnwrap(executed)
        XCTAssertEqual(outcome.result.done, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: data.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: original.path))
        XCTAssertEqual(try Data(contentsOf: history), historyBytes)
        XCTAssertEqual(try Data(contentsOf: helperPlist), helperBytes)
        let operation = try XCTUnwrap(outcome.result.ops.first)
        _ = try await client.restoreOperation(operation)
        XCTAssertEqual(try Data(contentsOf: data), expected)
        await store.stop()
        XCTAssertNil(watch.session)
        XCTAssertTrue(store.startsAppWatchOnLaunch)
        do {
            _ = try await client.applicationPresence(id: session.id)
            XCTFail("The previous launch retained server authority")
        } catch EbbClientError.http(let status, _, let code) {
            XCTAssertEqual(status, 410); XCTAssertEqual(code, "app-observation-expired")
        }
        let reopenedStore = EbbStore(connectionProvider: { client }, appObservationDefaults: defaults)
        addTeardownBlock { await reopenedStore.stop() }
        XCTAssertTrue(reopenedStore.watchesRemovedApps)
        XCTAssertNil(reopenedStore.removedApps.session)
        let restarted = expectation(description: "Relaunch starts a fresh baseline off the Apps page")
        let relaunch = reopenedStore.removedApps.$phase.sink { if $0 == .watching { restarted.fulfill() } }
        await reopenedStore.connect()
        await fulfillment(of: [restarted], timeout: 15); relaunch.cancel()
        XCTAssertEqual(reopenedStore.section, .overview)
        let fresh = try XCTUnwrap(reopenedStore.removedApps.session)
        XCTAssertNotEqual(fresh.id, session.id)
        XCTAssertTrue(fresh.candidates.isEmpty)
        reopenedStore.setApplicationObservation(false)
        await reopenedStore.removedApps.stop()
        XCTAssertNil(defaults.object(forKey: EbbStore.appWatchLaunchPreference))
        XCTAssertFalse(EbbStore(appObservationDefaults: defaults).watchesRemovedApps)
        do {
            _ = try await client.applicationPresence(id: fresh.id)
            XCTFail("Stop & forget retained server authority")
        } catch EbbClientError.http(let status, _, let code) {
            XCTAssertEqual(status, 410); XCTAssertEqual(code, "app-observation-expired")
        }
        let final: Status = try await client.get("/status")
        XCTAssertNil(final.last); XCTAssertFalse(final.scan.running)
        XCTAssertEqual(try Data(contentsOf: data), expected)
        XCTAssertEqual(try Data(contentsOf: helperPlist), helperBytes)
        await reopenedStore.stop()
        print("ok    native FSEvents owner, foreground handoff, empty selection, reviewed data-only Trash/Undo and explicit stop")
    }
}
