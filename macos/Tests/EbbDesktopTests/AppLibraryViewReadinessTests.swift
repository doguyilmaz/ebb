import AppKit
import Combine
import EbbCore
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppLibraryViewReadinessTests: XCTestCase {
    func testPageChangesDrainTheRetiredWatchAndSkipCancelledIntermediateAdmission() async throws {
        let token = "ebb.library-view-navigation-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let preferences = try XCTUnwrap(UserDefaults(suiteName: token))
        defer { session.invalidateAndCancel(); preferences.removePersistentDomain(forName: token) }
        let store = EbbStore(appsState: InstalledAppsState(preferences: preferences))
        store.connection = .ready(client); store.section = .apps; store.engineCapabilities = ["direct-app-inspection-v1"]
        let catalogue = ApplicationCatalogue(apps: [], locations: ["/owned/Apps"], complete: true)
        store.appsState.replaceCatalogue(catalogue); store.pages.loadedSections.insert(.apps)
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/apps/catalogue", data: try JSONEncoder().encode(catalogue))
        let first = AppLibraryFeedFixture(omittedPaths: ["/owned/retired"]), second = AppLibraryFeedFixture()
        let gate = AppLibraryStopGate()
        let old = AppLibraryChangeFeed(changes: first.feed.changes, omittedPaths: first.feed.omittedPaths, cancel: first.feed.cancel,
            stop: { await gate.wait(); await first.feed.stop() })
        let sequence = AppLibraryFeedSequence([old, second.feed])
        let freshness = AppLibraryFreshnessState(open: { try await sequence.open($0) })
        addTeardownBlock { await gate.release(); await freshness.stop(); await store.stop(); await ReviewFixtureTransport.shared.unregister(token) }
        let (host, window) = AppLibraryFixture.mount(InstalledAppsView(store: store, activity: AppActivity(runningPaths: []), freshness: freshness)
            .background(AppLibraryObservationHost(store: store, freshness: freshness)))
        defer { window.contentView = nil }
        await phase(.watching, in: freshness)
        guard freshness.phase == .watching else { return }
        let listing = store.appsState.listing, readID = store.appsState.catalogueReadID
        store.showAppsPage(.leftovers); host.layoutSubtreeIfNeeded()
        await gate.waitUntilEntered()
        await phase(.off, in: freshness)
        XCTAssertTrue(freshness.omittedPaths.isEmpty)

        store.showAppsPage(.library); host.layoutSubtreeIfNeeded()
        await phase(.preparing, in: freshness)
        store.showAppsPage(.leftovers); host.layoutSubtreeIfNeeded()
        await phase(.off, in: freshness)
        store.showAppsPage(.library); host.layoutSubtreeIfNeeded()
        await phase(.preparing, in: freshness)
        let before = await sequence.openedPaths; XCTAssertEqual(before, [["/owned/Apps"]])
        XCTAssertTrue(store.appsState.listing === listing); XCTAssertEqual(store.appsState.catalogueReadID, readID)
        await gate.release()
        await phase(.watching, in: freshness)
        let opened = await sequence.openedPaths; XCTAssertEqual(opened, [["/owned/Apps"], ["/owned/Apps"]])
        XCTAssertTrue(freshness.omittedPaths.isEmpty)
        if case .terminated = first.continuation.yield(.changed) {} else { XCTFail("Retired native feed still accepts invalidations") }
        let changed = expectation(description: "The final page owns a working native change feed")
        let updating = store.appsState.$catalogueReadID.dropFirst().sink { _ in changed.fulfill() }
        second.continuation.yield(.changed)
        await fulfillment(of: [changed], timeout: 2); updating.cancel()
        let writes = await ReviewFixtureTransport.shared.writes(token); XCTAssertEqual(writes, ["catalogue"])
        XCTAssertFalse(store.loading); XCTAssertNil(store.error)
    }

    func testRedrawsDoNotRetryADeferredReadWhileBusyAndIdleResumesItOnce() async throws {
        let token = "ebb.library-view-readiness-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let preferences = try XCTUnwrap(UserDefaults(suiteName: token))
        defer { session.invalidateAndCancel(); preferences.removePersistentDomain(forName: token) }
        let store = EbbStore(appsState: InstalledAppsState(preferences: preferences))
        store.connection = .ready(client); store.section = .apps; store.engineCapabilities = ["direct-app-inspection-v1"]
        let catalogue = ApplicationCatalogue(apps: [], locations: ["/owned/Apps"], complete: true)
        store.appsState.replaceCatalogue(catalogue); store.pages.loadedSections.insert(.apps)
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/apps/catalogue", data: try JSONEncoder().encode(catalogue))
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "catalogue")
        let feed = AppLibraryFeedFixture(), freshness = AppLibraryFreshnessState(open: { _ in feed.feed })
        addTeardownBlock { await gate.release(); await freshness.stop(); await store.stop(); await ReviewFixtureTransport.shared.unregister(token) }
        let ready = expectation(description: "The real Apps view starts its native observation task")
        let initial = freshness.$phase.sink { if $0 == .watching { ready.fulfill() } }
        let (host, window) = AppLibraryFixture.mount(InstalledAppsView(store: store, activity: AppActivity(runningPaths: []), freshness: freshness)
            .background(AppLibraryObservationHost(store: store, freshness: freshness)))
        defer { window.contentView = nil }
        await fulfillment(of: [ready], timeout: 2); initial.cancel()
        XCTAssertEqual(freshness.phase, .watching)
        guard freshness.phase == .watching else { return }

        let readID = store.appsState.catalogueReadID
        feed.continuation.yield(.changed); await gate.waitUntilHeld()
        store.busyAction = "Owned foreground fixture"; host.layoutSubtreeIfNeeded()
        let deferred = expectation(description: "The in-flight read is deferred while the foreground owner is busy")
        let deferral = freshness.$phase.sink { if $0 == .watching { deferred.fulfill() } }
        await gate.release(); await fulfillment(of: [deferred], timeout: 2); deferral.cancel()
        XCTAssertEqual(store.appsState.catalogueReadID, readID)
        await redrawWithoutRead(store, host, freshness)
        let heldWrites = await ReviewFixtureTransport.shared.writes(token); XCTAssertEqual(heldWrites, ["catalogue"])

        let resumed = expectation(description: "A real idle transition resumes the retained invalidation")
        let reading = store.appsState.$catalogueReadID.dropFirst().sink { _ in resumed.fulfill() }
        store.busyAction = nil; host.layoutSubtreeIfNeeded()
        await fulfillment(of: [resumed], timeout: 2); reading.cancel()
        await redrawWithoutRead(store, host, freshness)
        let idleWrites = await ReviewFixtureTransport.shared.writes(token); XCTAssertEqual(idleWrites, ["catalogue", "catalogue"])

        let changed = expectation(description: "A new native event remains responsive")
        let updating = store.appsState.$catalogueReadID.dropFirst().sink { _ in changed.fulfill() }
        feed.continuation.yield(.changed)
        await fulfillment(of: [changed], timeout: 2); updating.cancel()
        let finalWrites = await ReviewFixtureTransport.shared.writes(token); XCTAssertEqual(finalWrites, ["catalogue", "catalogue", "catalogue"])
        XCTAssertFalse(store.loading); XCTAssertNil(store.error)
    }

    private func redrawWithoutRead(_ store: EbbStore, _ host: NSView, _ freshness: AppLibraryFreshnessState) async {
        let noRead = expectation(description: "Unrelated view redraws must not admit another metadata read")
        noRead.isInverted = true
        let subscription = freshness.$phase.dropFirst().sink { if $0 == .refreshing { noRead.fulfill() } }
        for _ in 0..<40 { store.showHelp.toggle(); host.layoutSubtreeIfNeeded() }
        await fulfillment(of: [noRead], timeout: 0.15); subscription.cancel()
    }
    private func phase(_ expected: AppLibraryFreshnessPhase, in state: AppLibraryFreshnessState) async {
        let ready = expectation(description: "Actual Apps task reaches \(expected)")
        let subscription = state.$phase.sink { if $0 == expected { ready.fulfill() } }
        await fulfillment(of: [ready], timeout: 2); subscription.cancel()
        XCTAssertEqual(state.phase, expected)
    }
}
