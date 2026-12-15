import Combine
import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class WorkspaceRefreshTests: XCTestCase {
    private func fixture(_ body: (EbbStore, EbbClient, EbbClient, String, String) async throws -> Void) async throws {
        let oldToken = "refresh-old-" + UUID().uuidString, newToken = "refresh-new-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(oldToken, reviews: [])
        await ReviewFixtureTransport.shared.register(newToken, reviews: [])
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let url = try XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1"))
        let old = try EbbClient(baseURL: url, token: oldToken, session: session)
        let newer = try EbbClient(baseURL: url, token: newToken, session: session)
        try await seed(oldToken, name: "fresh-old"); try await seed(newToken, name: "fresh-new")
        let store = EbbStore(connectionProvider: { newer })
        store.connection = .ready(old); store.status = status("shown"); store.supportsReviewLifecycle = true
        store.section = .settings
        do { try await body(store, old, newer, oldToken, newToken) }
        catch { await store.stop(); await ReviewFixtureTransport.shared.unregister(oldToken); await ReviewFixtureTransport.shared.unregister(newToken); throw error }
        await store.stop(); await ReviewFixtureTransport.shared.unregister(oldToken); await ReviewFixtureTransport.shared.unregister(newToken)
    }
    private func status(_ name: String) -> Status {
        Status(version: "0.8.24", scan: ScanState(running: false), last: Meta(id: name, time: "2026-11-14T12:00:00Z", root: "/" + name), defaultRoot: "/" + name, fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
    }
    private func seed(_ token: String, name: String) async throws {
        try await respond(token, path: "/status", value: status(name))
        try await respond(token, path: "/health", value: Health(ok: true, version: "0.8.24", allowed: true, capabilities: ["review-lifecycle-v1"]))
        try await respond(token, path: "/duplicates/current", value: DuplicatesState())
        try await respond(token, path: "/settings", value: Settings(root: "/" + name, threads: 0, staleDays: 90, largeFile: "1GB", backgroundScans: false, lowSpaceGb: 20))
    }
    private func respond<T: Encodable>(_ token: String, path: String, value: T) async throws {
        await ReviewFixtureTransport.shared.respondWith(token, path: path, data: try JSONEncoder().encode(value))
    }
    private func fail(_ token: String, path: String, message: String) async throws {
        await ReviewFixtureTransport.shared.respondWith(token, path: path, status: 503, data: try JSONSerialization.data(withJSONObject: ["error": message]))
    }

    func testReviewListFailureDoesNotCloseAHealthyConnection() async throws {
        try await fixture { store, _, newer, _, newToken in
            try await fail(newToken, path: "/reviews", message: "Saved reviews unavailable")
            store.connection = .opening
            await store.connect()
            XCTAssertTrue(store.client === newer)
            XCTAssertEqual(store.status?.last?.id, "fresh-new")
            await store.load()
            XCTAssertEqual(store.settings?.root, "/fresh-new")
            XCTAssertNil(store.error)
        }
    }
    func testStatusFailureStillRefusesTheConnection() async throws {
        try await fixture { store, _, _, _, newToken in
            try await fail(newToken, path: "/status", message: "Status unavailable")
            store.connection = .opening
            await store.connect()
            if case .failed(let message) = store.connection { XCTAssertEqual(message, "Status unavailable") }
            else { XCTFail("Essential status failure must refuse the connection") }
        }
    }
    func testRefreshStillPublishesStatusAndPageWhenReviewsFail() async throws {
        try await fixture { store, _, _, token, _ in
            try await fail(token, path: "/reviews", message: "Saved reviews unavailable")
            await store.refresh()
            XCTAssertEqual(store.status?.last?.id, "fresh-old")
            XCTAssertEqual(store.settings?.root, "/fresh-old")
            XCTAssertNil(store.error, "The review list has its own retry surface")
            await store.refreshReviews()
            XCTAssertEqual(store.reviewQueueError, "Saved reviews unavailable")
        }
    }
    func testUsableResultsPublishBeforeAHeldReviewListReturns() async throws {
        try await fixture { store, _, _, token, _ in
            let usable = expectation(description: "Settings page usable before review response")
            let observation = store.$settings.compactMap { $0 }.first().sink { _ in usable.fulfill() }
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "reviews")
            let task = Task { await store.refresh() }
            await gate.waitUntilHeld()
            await fulfillment(of: [usable], timeout: 1)
            XCTAssertEqual(store.status?.last?.id, "fresh-old")
            await gate.release(); await task.value
            withExtendedLifetime(observation) {}
        }
    }
    func testReplacementConnectionRefreshDoesNotWaitForTheRetiredRefresh() async throws {
        try await fixture { store, _, newer, token, newToken in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "status")
            let retired = Task { await store.refresh() }
            await gate.waitUntilHeld(); store.connection = .ready(newer)
            await store.refresh()
            XCTAssertEqual(store.status?.last?.id, "fresh-new")
            let reads = await ReviewFixtureTransport.shared.reads(newToken)
            XCTAssertTrue(reads.contains("status"))
            await gate.release(); await retired.value
            XCTAssertEqual(store.status?.last?.id, "fresh-new")
            XCTAssertEqual(store.settings?.root, "/fresh-new")
        }
    }
    func testReviewReadRecoveryClearsItsOwnError() async throws {
        try await fixture { store, _, _, token, _ in
            try await fail(token, path: "/reviews", message: "Temporary review error")
            await store.refreshReviews()
            XCTAssertEqual(store.reviewQueueError, "Temporary review error")
            try await respond(token, path: "/reviews", value: ReviewsResponse(reviews: []))
            await store.refreshReviews()
            XCTAssertNil(store.reviewQueueError)
        }
    }
    func testEssentialRefreshFailureRetainsItsPreviousResultsAndReportsTheError() async throws {
        try await fixture { store, _, _, token, _ in
            try await fail(token, path: "/status", message: "Status unavailable")
            await store.refresh()
            XCTAssertEqual(store.status?.last?.id, "shown")
            XCTAssertEqual(store.error, "Status unavailable")
        }
    }
    func testInitialReviewReadDoesNotKeepTheConnectionTaskWaiting() async throws {
        try await fixture { store, _, newer, _, token in
            let opened = expectation(description: "Essential connection completed")
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "reviews")
            store.connection = .opening
            let task = Task { await store.connect(); opened.fulfill() }
            await gate.waitUntilHeld()
            await fulfillment(of: [opened], timeout: 1)
            XCTAssertTrue(store.client === newer)
            XCTAssertTrue(store.reviewQueuePhase.isLoading)
            await gate.release(); await task.value
        }
    }
    func testStopCancelsTheBackgroundReviewReadAndRetiresItsState() async throws {
        try await fixture { store, _, _, _, token in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "reviews")
            store.connection = .opening; await store.connect(); await gate.waitUntilHeld()
            let reading = try XCTUnwrap(store.reviewRefreshTask)
            await store.stop(); await reading.value
            XCTAssertNil(store.reviewRefreshTask)
            XCTAssertEqual(store.reviewQueuePhase, .unloaded)
            XCTAssertNil(store.reviewQueueError)
            XCTAssertTrue(store.reviewRefreshTasks.isEmpty)
            await gate.release()
        }
    }
    func testReconnectDrainsEarlierReviewReadsBeforeOpeningTheReplacement() async throws {
        try await fixture { store, _, newer, token, _ in
            let held = await ReviewFixtureTransport.shared.hold(token, endpoint: "reviews")
            store.startReviewRefresh()
            await held.waitUntilHeld()
            let first = store.reviewRefreshID
            store.startReviewRefresh()
            let second = store.reviewRefreshID
            await store.reconnect()

            XCTAssertTrue(store.client === newer)
            XCTAssertNil(store.reviewRefreshTasks[first])
            XCTAssertNil(store.reviewRefreshTasks[second])
            await held.release()
        }
    }
    func testSameConnectionRefreshesCoalesceAndFinishTheRequestedRepeat() async throws {
        try await fixture { store, _, _, token, _ in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "status")
            let first = Task { await store.refresh() }
            await gate.waitUntilHeld()
            let entered = expectation(description: "Second refresh entered")
            let second = Task { entered.fulfill(); await store.refresh() }
            await fulfillment(of: [entered], timeout: 1)
            await gate.release(); await first.value; await second.value
            let reads = await ReviewFixtureTransport.shared.reads(token)
            XCTAssertEqual(reads.filter { $0 == "status" }.count, 2)
            XCTAssertEqual(store.settings?.root, "/fresh-old")
            XCTAssertNil(store.workspaceRefresh)
            XCTAssertNil(store.error)
        }
    }
    func testStopCancelsTheOwnedWorkspaceRefreshWithoutPublishingItsHeldStatus() async throws {
        try await fixture { store, _, _, token, _ in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "status")
            let task = Task { await store.refresh() }
            await gate.waitUntilHeld(); await store.stop(); await task.value
            XCTAssertNil(store.workspaceRefresh)
            XCTAssertEqual(store.status?.last?.id, "shown")
            XCTAssertNil(store.error)
            await gate.release()
        }
    }
    func testSuccessfulReadKeepsTheChosenReviewErrorUntilAnExplicitRetry() async throws {
        try await fixture { store, _, _, _, _ in
            store.reviewQueueError = "The chosen review expired"
            await store.refreshReviews()
            XCTAssertEqual(store.reviewQueuePhase, .ready)
            XCTAssertEqual(store.reviewQueueError, "The chosen review expired")
            await store.refreshReviews(clearActionError: true)
            XCTAssertNil(store.reviewQueueError)
        }
    }
    func testAnOlderReviewFailureCannotReplaceANewerSuccessfulRead() async throws {
        try await fixture { store, _, _, token, _ in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "reviews")
            let old = Task { await store.refreshReviews() }
            await gate.waitUntilHeld(); await store.refreshReviews()
            try await fail(token, path: "/reviews", message: "Retired review read failed")
            await gate.release(); await old.value
            XCTAssertEqual(store.reviewQueuePhase, .ready)
            XCTAssertNil(store.reviewQueueError)
        }
    }
    func testCancellingAReviewReadKeepsItsKnownSnapshotAndReportsNoError() async throws {
        try await fixture { store, _, _, token, _ in
            await store.refreshReviews()
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "reviews")
            let task = Task { await store.refreshReviews() }
            await gate.waitUntilHeld(); task.cancel(); await gate.release(); await task.value
            XCTAssertEqual(store.reviewQueuePhase, .ready)
            XCTAssertNil(store.reviewQueueError)
        }
    }
    func testRetiredBackgroundCleanupCannotForgetItsNewerOwner() async throws {
        try await fixture { store, _, newer, token, newToken in
            let oldGate = await ReviewFixtureTransport.shared.hold(token, endpoint: "reviews")
            store.startReviewRefresh(); await oldGate.waitUntilHeld()
            let old = try XCTUnwrap(store.reviewRefreshTask)
            let newGate = await ReviewFixtureTransport.shared.hold(newToken, endpoint: "reviews")
            store.connection = .ready(newer); store.startReviewRefresh(); await newGate.waitUntilHeld()
            let current = try XCTUnwrap(store.reviewRefreshTask)
            await old.value
            XCTAssertNotNil(store.reviewRefreshTask)
            XCTAssertTrue(store.reviewQueuePhase.isLoading)
            await oldGate.release(); await newGate.release(); await current.value
            XCTAssertNil(store.reviewRefreshTask)
            XCTAssertEqual(store.reviewQueuePhase, .ready)
        }
    }
    private func seedCapacity(_ store: EbbStore, free: UInt64 = 40) async throws {
        let snapshot = try XCTUnwrap(store.status?.last)
        await store.capacityState.refresh(snapshot: snapshot) {
            VolumeCapacity(scanId: snapshot.id, root: snapshot.root, checkedAt: "2026-11-16T12:00:00Z", capacity: 100, used: 100-free, free: free)
        }
        XCTAssertEqual(store.capacityState.reading?.free, free)
    }

    func testInterruptedScanStopsPresentingLiveProgressUntilStatusRecovers() async throws {
        try await fixture { store, client, _, token, _ in
            let last = try XCTUnwrap(store.status?.last)
            func running(_ files: UInt64) -> Status {
                Status(version: "1.0.0", scan: .init(running: true, root: last.root, progress: .init(files: files)),
                       last: last, defaultRoot: last.root, fullDiskAccess: true, access: .init(kind: "app"),
                       askAvailable: false, sandboxed: true)
            }
            store.engineCapabilities.insert("live-folders-v1")
            store.accept(running(100))
            XCTAssertTrue(store.canPreviewScan)
            let context = WorkspaceContextModel(store: store)
            try await fail(token, path: "/status", message: "Offline")
            await store.pollConnection(client)
            XCTAssertTrue(context.statusUnavailable)
            XCTAssertFalse(store.canPreviewScan)
            XCTAssertFalse(store.scanRunning)
            XCTAssertTrue(store.working)
            XCTAssertTrue(store.canReconnect)
            XCTAssertNil(store.progress)
            XCTAssertNil(store.liveScan.activityTitle(isRunning: store.scanRunning))
            XCTAssertEqual(store.status?.last, last)
            try await respond(token, path: "/status", value: running(150))
            await store.pollConnection(client)
            XCTAssertNil(store.eventWarning)
            XCTAssertFalse(context.statusUnavailable)
            XCTAssertTrue(store.scanRunning)
            XCTAssertEqual(store.progress?.files, 150)
            store.updatesWarning = "Reconnecting"
            try await respond(token, path: "/status", value: running(250))
            await store.pollConnection(client)
            XCTAssertEqual(store.progress?.files, 250)
            XCTAssertEqual(store.eventWarning, store.updatesWarning)
        }
    }

    func testScanCompletionKeepsItsFinalSampleUntilStatusArrives() async throws {
        try await fixture { store, client, _, token, _ in
            let sample = EbbCore.Progress(files: 120, phase: "analyzing")
            store.progress = sample
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "status")
            let done = Task { try await store.receive(EbbEvent(name: "scan.done", data: Data()), from: client) }
            await gate.waitUntilHeld()
            XCTAssertEqual(store.progress, sample)
            XCTAssertEqual(ScanMeter.fraction(store.progress), 1)
            await gate.release()
            try await done.value
            XCTAssertFalse(store.scanRunning)
            XCTAssertNil(store.progress)
            XCTAssertEqual(store.status?.last?.id, "fresh-old")
        }
    }

    func testCompletionCanHandOffToANewScanAtTheSameLocation() async throws {
        try await fixture { store, client, _, token, _ in
            let saved = try XCTUnwrap(store.status)
            func running(_ progress: EbbCore.Progress) -> Status {
                Status(version: saved.version, scan: .init(running: true, root: saved.defaultRoot, progress: progress),
                       last: saved.last, defaultRoot: saved.defaultRoot, fullDiskAccess: true, access: saved.access,
                       askAvailable: false, sandboxed: true)
            }
            store.accept(running(.init(files: 150, phase: "analyzing")))
            let next = EbbCore.Progress(files: 4, estimatedItems: 200)
            try await respond(token, path: "/status", value: running(next))
            try await store.receive(EbbEvent(name: "scan.done", data: Data()), from: client)
            XCTAssertTrue(store.scanRunning)
            XCTAssertEqual(store.progress, next)
        }
    }

    func testFailedCompletionRefreshRetiresTheMeterUntilReconnected() async throws {
        try await fixture { store, client, _, token, _ in
            store.progress = .init(files: 120, phase: "analyzing")
            try await fail(token, path: "/status", message: "Offline")
            try await store.receive(EbbEvent(name: "scan.done", data: Data()), from: client)
            XCTAssertNil(store.progress)
            XCTAssertFalse(store.scanRunning)
            XCTAssertTrue(store.statusUnavailable)
            try await respond(token, path: "/status", value: status("recovered"))
            await store.refresh()
            XCTAssertFalse(store.statusUnavailable)
        }
    }

    func testNewProgressWinsOverALateHeartbeatFailure() async throws {
        try await fixture { store, client, _, token, _ in
            try await fail(token, path: "/status", message: "Offline")
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "status")
            let poll = Task { await store.pollConnection(client) }
            await gate.waitUntilHeld()
            let data = try JSONEncoder().encode(EbbCore.Progress(files: 110, estimatedItems: 500))
            try await store.receive(EbbEvent(name: "scan.progress", data: data), from: client)
            await gate.release()
            await poll.value
            XCTAssertTrue(store.scanRunning)
            XCTAssertEqual(store.progress?.files, 110)
            XCTAssertNil(store.eventWarning)
        }
    }

    func testDuplicateReadFailureDoesNotReportAnEngineOutage() async throws {
        try await fixture { store, client, _, token, _ in
            try await respond(token, path: "/status", value: XCTUnwrap(store.status))
            store.duplicates = DuplicatesState(running: true)
            try await fail(token, path: "/duplicates", message: "Not ready")
            await store.pollConnection(client)
            XCTAssertNil(store.eventWarning)
            XCTAssertTrue(store.duplicates?.running == true)
        }
    }

    func testHeartbeatAndExplicitRefreshFailureRetireCurrentCapacity() async throws {
        try await fixture { store, old, _, token, _ in
            try await fail(token, path: "/status", message: "Offline")
            try await seedCapacity(store)
            await store.pollConnection(old)
            XCTAssertNil(store.capacityState.reading)
            XCTAssertNotNil(store.eventWarning)
            XCTAssertEqual(store.status?.last?.id, "shown")
            try await seedCapacity(store)
            await store.refresh()
            XCTAssertNil(store.capacityState.reading)
            XCTAssertEqual(store.error, "Offline")
        }
    }

    func testConnectionReplacementImmediatelyRetiresCapacityAndRejectsLateHeartbeat() async throws {
        for failOld in [false, true] {
            try await fixture { store, old, newer, token, _ in
                if failOld { try await fail(token, path: "/status", message: "Old connection offline") }
                try await seedCapacity(store)
                let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "status")
                let retired = Task { await store.pollConnection(old) }
                await gate.waitUntilHeld()
                store.connection = .ready(newer)
                XCTAssertNil(store.capacityState.reading)
                try await seedCapacity(store, free: 55)
                await gate.release(); await retired.value
                XCTAssertEqual(store.capacityState.reading?.free, 55)
                XCTAssertEqual(store.status?.last?.id, "shown")
                XCTAssertNil(store.eventWarning)
            }
        }
    }

    func testHeartbeatRefreshesCapacityWithoutChangingTheScan() async throws {
        try await fixture { store, old, _, token, _ in
            let original = try XCTUnwrap(store.status)
            let snapshot = try XCTUnwrap(original.last)
            store.engineCapabilities.insert("current-volume-capacity-v1")
            try await respond(token, path: "/status", value: original)
            let current = VolumeCapacity(scanId: snapshot.id, root: snapshot.root, checkedAt: "2026-11-16T12:00:00.123456Z", capacity: 100, used: 45, free: 55)
            try await respond(token, path: "/volume/current", value: current)
            var progressUpdates: [EbbCore.Progress?] = []
            let observation = store.liveScan.$progress.dropFirst().sink { progressUpdates.append($0) }
            defer { observation.cancel() }
            await store.pollConnection(old)
            XCTAssertEqual(store.capacityState.reading, current)
            XCTAssertEqual(store.status?.last, snapshot)
            XCTAssertTrue(progressUpdates.isEmpty)
            let live = EbbCore.Progress(files: 10)
            store.progress = live
            await store.pollConnection(old)
            await store.pollConnection(old)
            XCTAssertEqual(progressUpdates, [live, nil])
            let reads = await ReviewFixtureTransport.shared.reads(token)
            XCTAssertTrue(reads.contains("current"))
        }
    }

}
