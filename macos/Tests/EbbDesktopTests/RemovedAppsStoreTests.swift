import AppKit
import Combine
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class RemovedAppsStoreTests: XCTestCase {
    func testSessionOnlyWatchDoesNotChangeLaunchPreference() async throws {
        let name = "ebb-session-watch-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = EbbStore(appObservationDefaults: defaults)
        store.startApplicationObservationOnEveryLaunch()
        XCTAssertFalse(store.watchesRemovedApps, "A disconnected store cannot opt into a launch watch")
        store.setApplicationObservation(true)
        XCTAssertTrue(store.watchesRemovedApps)
        XCTAssertNil(defaults.object(forKey: EbbStore.appWatchLaunchPreference))
        XCTAssertFalse(EbbStore(appObservationDefaults: defaults).watchesRemovedApps)
        await store.stop()
    }

    func testForegroundWorkDoesNotBlockOptInAndCancellingItPreventsLaterStartup() async throws {
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let transport = URLSession(configuration: configuration); defer { transport.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "owned-watch-intent", session: transport)
        let store = EbbStore()
        XCTAssertFalse(store.canEnableApplicationObservation)
        store.engineCapabilities = ["app-observation-review-v1"]
        XCTAssertFalse(store.canEnableApplicationObservation)
        store.connection = .ready(client)
        store.busyAction = "Owned foreground task"
        XCTAssertTrue(store.canEnableApplicationObservation)
        XCTAssertFalse(store.applicationObservationMayRead)
        store.setApplicationObservation(true)
        XCTAssertTrue(store.watchesRemovedApps)
        XCTAssertEqual(store.removedApps.phase, .off)
        store.setApplicationObservation(false)
        await store.removedApps.stop()
        store.busyAction = nil
        XCTAssertFalse(store.watchesRemovedApps)
        XCTAssertEqual(store.removedApps.phase, .off)
        XCTAssertNil(store.removedApps.session)
        await store.stop()
    }

    func testReadinessGateRequiresEveryForegroundOwnerAndPublishesSameValueCheckpoints() {
        let gate = AppObservationReadiness()
        var values: [Bool] = []; gate.changed = { values.append($0) }
        gate.setBusy(.scan, true); gate.setBusy(.cleanup, true)
        gate.setBusy(.scan, false); XCTAssertFalse(gate.isEligible)
        gate.setBusy(.cleanup, false); XCTAssertTrue(gate.isEligible)
        gate.setBusy(.scan, false)
        XCTAssertEqual(values, [false, false, false, true, true])
    }

    func testObserverOutlivesAppsPageAndResumesFromPublishedForegroundState() async throws {
        let feed = AppLibraryFeedFixture(), backend = AppPresenceFixtureClient()
        let opened = expectation(description: "App-owned feed open")
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in opened.fulfill(); return feed.feed }))
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let transport = URLSession(configuration: configuration); defer { transport.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "owned-observer-fixture", session: transport)
        let store = EbbStore(removedApps: state)
        store.engineCapabilities = ["direct-app-inspection-v1", "app-observation-review-v1"]
        store.connection = .ready(client)
        addTeardownBlock { await backend.releaseAll(); await store.stop() }
        let ready = expectation(description: "Watch ready")
        let observation = state.$phase.sink { if $0 == .watching { ready.fulfill() } }
        state.start(client: backend, paths: [])
        await fulfillment(of: [ready, opened], timeout: 2); observation.cancel()
        store.watchesRemovedApps = true
        XCTAssertEqual(store.section, .overview)
        store.busyAction = "Owned foreground task"
        feed.continuation.yield(.changed)
        let before = await backend.counts(); XCTAssertNil(before["refresh"])
        let resumed = expectation(description: "Metadata resumes without an Apps view")
        await backend.expect("refresh", resumed)
        store.busyAction = nil
        await fulfillment(of: [resumed], timeout: 2)
        XCTAssertEqual(store.section, .overview)
        await store.stop()
        XCTAssertEqual(state.phase, .off)
    }

    func testPrivateCandidateInvalidationRetiresOnlyObservedInspector() async throws {
        let candidate = AppPresenceFixtureClient.candidate(), path = "/Users/sample/Library/Preferences/org.example.fixture.plist"
        let report = ApplicationInspectionReport(application: candidate.application, locations: [ApplicationInspectionLocation(path: path, role: "data", state: "measured", bytes: 4096, alloc: 4096)], complete: true, applicationMissing: true)
        let inspectorClient = AppInspectionFixtureClient(report: report), store = EbbStore()
        let selection = ApplicationPresenceSelection(session: String(repeating: "a", count: 32), candidate: candidate.id)
        let ready = expectation(description: "Observed inspector ready")
        let observation = store.appInspection.$phase.sink { if $0.ready != nil { ready.fulfill() } }
        store.appInspection.inspect(candidate.application, presence: selection, client: inspectorClient)
        await fulfillment(of: [ready], timeout: 2); observation.cancel()
        store.reconcileRemovedApplicationInspection(nil)
        await store.appInspection.stop()
        if case .idle = store.appInspection.phase {} else { XCTFail("Retired observation kept measured UI authority") }
        XCTAssertNil(store.appInspection.phase.ready)
        await store.stop()
    }

    func testMenuExposesLeftBehindWithoutCreatingAnotherStatusItem() throws {
        let name = "ebb-left-behind-menu-" + UUID().uuidString
        let preferences = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { preferences.removePersistentDomain(forName: name) }
        preferences.set(false, forKey: "showMenuBar")
        let store = EbbStore(); store.engineCapabilities = ["app-observation-review-v1"]
        let controller = EbbMenuBarController(store: store, preferences: preferences)
        let menu = NSMenu(); controller.menuNeedsUpdate(menu)
        XCTAssertTrue(menu.items.contains { $0.title == "Left behind files" && $0.action != nil })
        XCTAssertTrue(menu.items.contains { $0.title == "Remove an app…" && $0.action != nil })
        controller.invalidate()
    }

    func testUncertainCandidateKeepsEarlierRowsWithoutReadyRemovalAuthority() async throws {
        let candidate = AppPresenceFixtureClient.candidate(), path = "/Users/sample/Library/Caches/org.example.fixture"
        let report = ApplicationInspectionReport(application: candidate.application, locations: [ApplicationInspectionLocation(path: path, role: "data", state: "measured", bytes: 4096, alloc: 4096)], complete: true, applicationMissing: true)
        let inspectorClient = AppInspectionFixtureClient(report: report), store = EbbStore()
        let id = String(repeating: "a", count: 32)
        let ready = expectation(description: "Observed inspector ready")
        let observation = store.appInspection.$phase.sink { if $0.ready != nil { ready.fulfill() } }
        store.appInspection.inspect(candidate.application, presence: ApplicationPresenceSelection(session: id, candidate: candidate.id), client: inspectorClient)
        await fulfillment(of: [ready], timeout: 2); observation.cancel()
        let before = try XCTUnwrap(store.appInspection.phase.ready)
        store.reconcileRemovedApplicationInspection(ApplicationPresenceSession(id: id, state: "needs-refresh", created: "", expires: "", candidates: [candidate]))
        XCTAssertNil(store.appInspection.phase.ready)
        XCTAssertTrue(store.appInspection.phase.displayed?.inventory.roots.first === before.inventory.roots.first)
        if case .expired = store.appInspection.phase {} else { XCTFail("Uncertain observation retained a current review") }
        await store.stop()
    }
}
