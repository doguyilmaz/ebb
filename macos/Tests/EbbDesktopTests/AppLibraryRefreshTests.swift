import AppKit
import Combine
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class AppLibraryRefreshTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Studio", bundleId: "org.example.Studio", version: "1.0.0", path: "/owned/Apps/Studio.app")
    private func workspace(cold: Bool = false, freshness: AppLibraryFreshnessState = AppLibraryFreshnessState()) async throws -> (EbbStore, EbbClient, String, URLSession) {
        let token = "library-refresh-fixture-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config)
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let preferences = try XCTUnwrap(UserDefaults(suiteName: token))
        let store = EbbStore(appsState: InstalledAppsState(preferences: preferences, freshness: freshness)); store.connection = .ready(client); store.section = .apps; store.engineCapabilities = ["direct-app-inspection-v1"]
        if cold {
            store.section = .overview
            store.sectionHoldNanoseconds = 8_000_000_000
        } else {
            store.appsState.replaceCatalogue(ApplicationCatalogue(apps: [app], locations: ["/owned/Apps"], complete: true))
        }
        return (store, client, token, session)
    }
    private func respond(_ token: String, apps: [ApplicationMetadata], complete: Bool = true, revision: String? = nil) async throws {
        let catalogue = ApplicationCatalogue(apps: apps, locations: ["/owned/Apps"], complete: complete, issues: complete ? [] : [ApplicationCatalogueIssue(path: "/owned/Apps", message: "Owned partial read")], revision: revision)
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/apps/catalogue", data: try JSONEncoder().encode(catalogue))
    }
    func testFirstLibrarySelectionStartsOneReadBeforeTheViewLoads() async throws {
        let (store, _, token, session) = try await workspace(cold: true)
        defer { session.invalidateAndCancel(); UserDefaults(suiteName: token)?.removePersistentDomain(forName: token) }
        try await respond(token, apps: [app])
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "catalogue")
        store.selectSidebarSection(.apps, browseMode: .sunburst)
        let read = try XCTUnwrap(store.pages.task)
        await gate.waitUntilHeld()
        XCTAssertTrue(store.loading)
        XCTAssertEqual(store.displayedSection, .overview)
        let load = Task { await store.load() }
        await Task.yield()
        await gate.release()
        await load.value
        await read.value
        XCTAssertFalse(store.loading)
        XCTAssertNil(store.pages.task)
        XCTAssertEqual(store.displayedSection, .apps)
        XCTAssertEqual(store.appsState.catalogue?.apps, [app])
        XCTAssertEqual(store.appInspection.phase.path, app.path)
        let writes = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertEqual(writes.filter { $0 == "catalogue" }.count, 1)
        await store.stop()
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testChangingAppsTabRetiresTheFirstLibraryRead() async throws {
        let (store, _, token, session) = try await workspace(cold: true)
        defer { session.invalidateAndCancel(); UserDefaults(suiteName: token)?.removePersistentDomain(forName: token) }
        try await respond(token, apps: [app])
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "catalogue")
        store.selectSidebarSection(.apps, browseMode: .sunburst)
        let read = try XCTUnwrap(store.pages.task)
        await gate.waitUntilHeld()
        store.showAppsPage(.updates)
        await gate.release()
        await read.value
        XCTAssertFalse(store.loading)
        XCTAssertNil(store.appsState.catalogue)
        XCTAssertNil(store.appInspection.phase.path)
        XCTAssertFalse(store.pages.loadedSections.contains(.apps))
        store.section = .overview
        store.selectSidebarSection(.apps, browseMode: .sunburst)
        XCTAssertNil(store.pages.task)
        await store.stop()
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testFirstLibraryReadCannotPublishForAnEarlierSetOfLocations() async throws {
        let (store, _, token, session) = try await workspace(cold: true)
        defer { session.invalidateAndCancel(); UserDefaults(suiteName: token)?.removePersistentDomain(forName: token) }
        try await respond(token, apps: [app])
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "catalogue")
        store.selectSidebarSection(.apps, browseMode: .sunburst)
        let read = try XCTUnwrap(store.pages.task)
        await gate.waitUntilHeld()
        XCTAssertTrue(store.appsState.includeChosenPaths(["/owned/Extra.app"]))
        await gate.release()
        await read.value
        XCTAssertNil(store.appsState.catalogue)
        XCTAssertNil(store.appInspection.phase.path)
        XCTAssertFalse(store.pages.loadedSections.contains(.apps))
        XCTAssertFalse(store.loading)
        await store.stop()
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testQuietReadUpdatesMetadataWithoutAGlobalLoadingPanelAndPartialReadKeepsRows() async throws {
        let (store, client, token, session) = try await workspace(); defer { session.invalidateAndCancel(); UserDefaults(suiteName: token)?.removePersistentDomain(forName: token) }
        let updated = ApplicationMetadata(name: app.name, bundleId: app.bundleId, version: "2.0.0", path: app.path)
        try await respond(token, apps: [updated])
        let result = try await store.refreshLiveAppLibrary(client: client, paths: [])
        guard case .updated = result else { XCTFail("Current complete read should publish"); return }
        XCTAssertEqual(store.appsState.catalogue?.apps, [updated]); XCTAssertFalse(store.loading); XCTAssertNil(store.error)
        let listing = store.appsState.listing
        try await respond(token, apps: [], complete: false)
        let partial = try await store.refreshLiveAppLibrary(client: client, paths: [])
        guard case .incomplete = partial else { XCTFail("Missing rows in partial data are not removals"); return }
        XCTAssertTrue(store.appsState.listing === listing); XCTAssertEqual(store.appsState.selectedPath, app.path)
        let requests = await ReviewFixtureTransport.shared.writes(token); XCTAssertEqual(requests, ["catalogue", "catalogue"])
        await store.stop(); await ReviewFixtureTransport.shared.unregister(token)
    }
    func testCachedEntryLetsAnInFlightLibraryRefreshPublish() async throws {
        let (store, client, token, session) = try await workspace()
        defer { session.invalidateAndCancel(); UserDefaults(suiteName: token)?.removePersistentDomain(forName: token) }
        store.pages.loadedSections.insert(.apps)
        let added = ApplicationMetadata(name: "New app", bundleId: "org.example.New", path: "/owned/Apps/New.app")
        try await respond(token, apps: [app, added])
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "catalogue")
        let read = Task { try await store.refreshLiveAppLibrary(client: client, paths: []) }
        await gate.waitUntilHeld()
        var loadingChanges: [Bool] = []
        let observation = store.$loading.dropFirst().sink { loadingChanges.append($0) }
        await store.load()
        observation.cancel()
        await gate.release()
        let outcome = try await read.value
        XCTAssertTrue(loadingChanges.isEmpty, "Unexpected loading notifications: \(loadingChanges)")
        XCTAssertEqual(store.appsState.catalogue?.apps, [app, added])
        let requests = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertEqual(requests, ["catalogue"])
        await store.stop()
        await ReviewFixtureTransport.shared.unregister(token)
        guard case .updated = outcome else { return XCTFail("A cached presentation discarded a current catalogue") }
    }

    func testLeavingAnActivePageLoadClearsProgressAndRetiresItsResult() async throws {
        let (store, _, token, session) = try await workspace()
        defer { session.invalidateAndCancel(); UserDefaults(suiteName: token)?.removePersistentDomain(forName: token) }
        try await respond(token, apps: [])
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "catalogue")
        var loadingChanges: [Bool] = []
        let observation = store.$loading.dropFirst().sink { loadingChanges.append($0) }
        let load = Task { await store.load(force: true) }
        await gate.waitUntilHeld()
        XCTAssertTrue(store.loading)
        store.section = .settings
        XCTAssertFalse(store.loading)
        await gate.release()
        await load.value
        observation.cancel()
        XCTAssertEqual(loadingChanges, [true, false])
        XCTAssertEqual(store.appsState.catalogue?.apps, [app])
        await store.stop()
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testAReadRetiredByPageReloadCannotReplaceItsNewerLibrary() async throws {
        let (store, client, token, session) = try await workspace(); defer { session.invalidateAndCancel(); UserDefaults(suiteName: token)?.removePersistentDomain(forName: token) }
        try await respond(token, apps: [])
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "catalogue")
        let old = Task { try await store.refreshLiveAppLibrary(client: client, paths: []) }; await gate.waitUntilHeld()
        let updated = ApplicationMetadata(name: "New app", bundleId: "org.example.New", path: "/owned/Apps/New.app")
        try await respond(token, apps: [updated])
        await store.load(force: true)
        await gate.release(); let result = try await old.value
        guard case .retired = result else { XCTFail("Page reload owns the newer page request"); return }
        XCTAssertEqual(store.appsState.catalogue?.apps, [updated]); XCTAssertNil(store.status?.last)
        await store.stop(); await ReviewFixtureTransport.shared.unregister(token)
    }
    func testLibraryWatcherSurvivesTabAndSectionChangesAndReadsHiddenChangesOnReturn() async throws {
        let feed = AppLibraryFeedFixture()
        let sequence = AppLibraryFeedSequence([feed.feed])
        let freshness = AppLibraryFreshnessState(open: { paths in
            let source = try await sequence.open(paths)
            feed.continuation.yield(.initial)
            return source
        })
        let (store, _, token, session) = try await workspace(freshness: freshness)
        defer { session.invalidateAndCancel(); UserDefaults(suiteName: token)?.removePersistentDomain(forName: token) }
        store.pages.loadedSections.insert(.apps)
        store.updateDisplayedSection()
        try await respond(token, apps: [])
        let initial = expectation(description: "Catalogue read after opening watch")
        let first = store.appsState.$catalogueReadID.dropFirst().sink { _ in initial.fulfill() }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store))
        defer { window.contentView = nil }
        await fulfillment(of: [initial], timeout: 3)
        first.cancel()
        let listing = store.appsState.listing

        let unexpected = expectation(description: "An unchanged tab return does not reread the catalogue")
        unexpected.isInverted = true
        let quiet = store.appsState.$catalogueReadID.dropFirst().sink { _ in unexpected.fulfill() }
        store.showAppsPage(.updates)
        host.layoutSubtreeIfNeeded()
        await Task.yield()
        store.showAppsPage(.library)
        host.layoutSubtreeIfNeeded()
        await Task.yield()
        store.section = .overview
        host.layoutSubtreeIfNeeded()
        await Task.yield()
        store.section = .apps
        host.layoutSubtreeIfNeeded()
        await fulfillment(of: [unexpected], timeout: 0.15)
        XCTAssertTrue(store.appsState.listing === listing)
        quiet.cancel()

        store.showAppsPage(.leftovers)
        host.layoutSubtreeIfNeeded()
        try await respond(token, apps: [app])
        feed.continuation.yield(.changed)
        let hidden = try await store.refreshLiveAppLibrary(client: XCTUnwrap(store.client), paths: [])
        guard case .deferred = hidden else { return XCTFail("Hidden Library must defer its read") }
        let beforeReturn = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertEqual(beforeReturn.filter { $0 == "catalogue" }.count, 1)
        let refreshed = expectation(description: "The retained invalidation refreshes the catalogue")
        let change = store.appsState.$catalogueReadID.dropFirst().sink { _ in refreshed.fulfill() }
        store.showAppsPage(.library)
        host.layoutSubtreeIfNeeded()
        await fulfillment(of: [refreshed], timeout: 3)
        change.cancel()
        XCTAssertEqual(store.appsState.catalogue?.apps, [app])
        let requests = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertEqual(requests.filter { $0 == "catalogue" }.count, 2)
        let stoppedWhileMounted = await feed.drain.stopped
        XCTAssertFalse(stoppedWhileMounted)
        store.section = .overview
        host.layoutSubtreeIfNeeded()
        feed.continuation.yield(.changed)
        let covered = expectation(description: "Storage leaves the retained invalidation pending")
        covered.isInverted = true
        let hiddenRead = store.appsState.$catalogueReadID.dropFirst().sink { _ in covered.fulfill() }
        await fulfillment(of: [covered], timeout: 0.15)
        hiddenRead.cancel()
        let beforeReentry = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertEqual(beforeReentry.filter { $0 == "catalogue" }.count, 2)

        let resumed = expectation(description: "Returning to Apps reads the pending change")
        let returning = store.appsState.$catalogueReadID.dropFirst().sink { _ in resumed.fulfill() }
        store.section = .apps
        host.layoutSubtreeIfNeeded()
        await fulfillment(of: [resumed], timeout: 3)
        returning.cancel()
        let opens = await sequence.openedPaths
        XCTAssertEqual(opens, [["/owned/Apps"]])
        let afterReentry = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertEqual(afterReentry.filter { $0 == "catalogue" }.count, 3)

        store.section = .overview
        store.connection = .opening
        host.layoutSubtreeIfNeeded()
        let drained = expectation(description: "Disconnecting releases the retained folder watch")
        Task { await feed.drain.waitUntilStopped(); drained.fulfill() }
        await fulfillment(of: [drained], timeout: 3)
        await store.stop()
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testReturningToAReplacedLibraryRootOpensANewWatchAndReadsOnce() async throws {
        let first = AppLibraryFeedFixture()
        let second = AppLibraryFeedFixture()
        var original = first.feed
        original.coversCurrentDirectories = { false }
        let sequence = AppLibraryFeedSequence([original, second.feed])
        first.continuation.yield(.initial)
        second.continuation.yield(.initial)
        let freshness = AppLibraryFreshnessState(open: { try await sequence.open($0) })
        let (store, _, token, session) = try await workspace(freshness: freshness)
        defer { session.invalidateAndCancel(); UserDefaults(suiteName: token)?.removePersistentDomain(forName: token) }
        store.pages.loadedSections.insert(.apps)
        store.updateDisplayedSection()
        try await respond(token, apps: [])
        let initial = expectation(description: "Initial catalogue published")
        let initialRead = store.appsState.$catalogueReadID.dropFirst().sink { _ in initial.fulfill() }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store))
        defer { window.contentView = nil }
        await fulfillment(of: [initial], timeout: 3)
        initialRead.cancel()
        store.section = .overview
        host.layoutSubtreeIfNeeded()
        await Task.yield()

        let replacement = expectation(description: "Replacement watch reads the new directory")
        let nextRead = store.appsState.$catalogueReadID.dropFirst().sink { _ in replacement.fulfill() }
        store.section = .apps
        host.layoutSubtreeIfNeeded()
        await fulfillment(of: [replacement], timeout: 3)
        nextRead.cancel()
        let opened = await sequence.openedPaths
        let stopped = await first.drain.stopped
        let writes = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertEqual(opened, [["/owned/Apps"], ["/owned/Apps"]])
        XCTAssertTrue(stopped)
        XCTAssertEqual(writes.filter { $0 == "catalogue" }.count, 2)
        await store.stop()
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testTabRoundTripDuringReadKeepsTheInvalidationWithoutPublishingOldMetadata() async throws {
        let (store, client, token, session) = try await workspace()
        defer { session.invalidateAndCancel(); UserDefaults(suiteName: token)?.removePersistentDomain(forName: token) }
        try await respond(token, apps: [])
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "catalogue")
        let inFlight = Task { try await store.refreshLiveAppLibrary(client: client, paths: []) }
        await gate.waitUntilHeld()
        store.showAppsPage(.updates)
        store.showAppsPage(.library)
        await gate.release()
        let result = try await inFlight.value
        guard case .deferred = result else { return XCTFail("The next eligible read must recheck the catalogue") }
        XCTAssertEqual(store.appsState.catalogue?.apps, [app])
        await store.stop()
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testASectionChangeDuringReadPreservesThePendingRefresh() async throws {
        let (store, client, token, session) = try await workspace()
        defer { session.invalidateAndCancel(); UserDefaults(suiteName: token)?.removePersistentDomain(forName: token) }
        try await respond(token, apps: [])
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "catalogue")
        let pending = Task { try await store.refreshLiveAppLibrary(client: client, paths: []) }
        await gate.waitUntilHeld()
        store.section = .overview
        store.section = .apps
        await gate.release()
        let outcome = try await pending.value
        guard case .deferred = outcome else { return XCTFail("A previous visit cannot consume the change") }
        XCTAssertEqual(store.appsState.catalogue?.apps, [app])
        // Returning starts a separate file check for the selected app. Catalogue reads wait for it.
        await store.appInspection.stop()
        let resumed = try await store.refreshLiveAppLibrary(client: client, paths: [])
        guard case .updated = resumed else { return XCTFail("The new visit must be able to refresh") }
        XCTAssertEqual(store.appsState.catalogue?.apps, [])
        await store.stop()
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testAnInterlockAppearingDuringTheReadDefersInsteadOfReplacingTheLibrary() async throws {
        let (store, client, token, session) = try await workspace(); defer { session.invalidateAndCancel(); UserDefaults(suiteName: token)?.removePersistentDomain(forName: token) }
        try await respond(token, apps: [])
        let listing = store.appsState.listing, gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "catalogue")
        let read = Task { try await store.refreshLiveAppLibrary(client: client, paths: []) }; await gate.waitUntilHeld()
        store.busyAction = "Owned mutation fixture"
        await gate.release(); let result = try await read.value
        guard case .deferred = result else { XCTFail("An active mutation should defer publication"); return }
        XCTAssertTrue(store.appsState.listing === listing)
        store.busyAction = nil
        let resumed = try await store.refreshLiveAppLibrary(client: client, paths: [])
        guard case .updated = resumed else { XCTFail("Idle request should publish"); return }
        XCTAssertTrue(store.appsState.listing.entries.isEmpty)
        await store.stop(); await ReviewFixtureTransport.shared.unregister(token)
    }
    func testAReadFromThePreviousConnectionCannotPublish() async throws {
        let (store, client, token, session) = try await workspace(); defer { session.invalidateAndCancel(); UserDefaults(suiteName: token)?.removePersistentDomain(forName: token) }
        try await respond(token, apps: [])
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "catalogue")
        let old = Task { try await store.refreshLiveAppLibrary(client: client, paths: []) }; await gate.waitUntilHeld()
        let replacement = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "new-owned-fixture", session: session)
        store.connection = .ready(replacement)
        await gate.release(); let result = try await old.value
        guard case .retired = result else { XCTFail("Old connection"); return }
        XCTAssertEqual(store.appsState.catalogue?.apps, [app])
        await store.stop(); await ReviewFixtureTransport.shared.unregister(token)
    }
    func testManualReadKeepsTheOpenCheckAndOnlyExpiresItAfterAChangedCatalogue() async throws {
        let (store, client, token, session) = try await workspace(); defer { session.invalidateAndCancel(); UserDefaults(suiteName: token)?.removePersistentDomain(forName: token) }
        let report = ApplicationInspectionReport(application: app, locations: [], complete: true, catalogueRevision: "first-proof")
        let inspection = AppInspectionFixtureClient(report: report), ready = expectation(description: "Owned inspection ready")
        let subscription = store.appInspection.$phase.sink { if $0.ready != nil { ready.fulfill() } }
        store.appInspection.inspect(app, client: inspection, paths: [])
        await fulfillment(of: [ready], timeout: 2); subscription.cancel()
        let id = try XCTUnwrap(store.appInspection.phase.ready?.id)
        let selected = store.appInspection.selected, listing = store.appsState.listing
        let freshness = AppLibraryFreshnessState()
        let read: @MainActor () async throws -> AppLibraryRefreshOutcome = {
            try await store.refreshLiveAppLibrary(client: client, paths: [])
        }
        try await respond(token, apps: [app], revision: "first-proof")
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "catalogue")
        let manual = Task { await freshness.refreshManually(read) }
        await gate.waitUntilHeld()
        XCTAssertEqual(freshness.phase, .refreshing)
        XCTAssertFalse(store.loading)
        XCTAssertEqual(store.appInspection.phase.ready?.id, id)
        XCTAssertEqual(store.appInspection.selected, selected)
        await gate.release(); await manual.value
        XCTAssertTrue(store.appsState.listing === listing)
        XCTAssertEqual(store.appInspection.phase.ready?.id, id)

        try await respond(token, apps: [], complete: false)
        await freshness.refreshManually(read)
        XCTAssertTrue(freshness.phase.needsAttention)
        XCTAssertEqual(freshness.issues.count, 1)
        XCTAssertTrue(store.appsState.listing === listing)
        XCTAssertEqual(store.appInspection.phase.ready?.id, id)
        XCTAssertEqual(store.appInspection.selected, selected)
        try await respond(token, apps: [app], revision: "second-proof")
        await freshness.refreshManually(read)
        XCTAssertFalse(freshness.phase.needsAttention)
        XCTAssertTrue(freshness.issues.isEmpty)
        XCTAssertNil(store.appInspection.phase.ready)
        XCTAssertEqual(store.appInspection.phase.displayed?.id, id)
        guard case .expired = store.appInspection.phase else { XCTFail("Changed app needs another review"); return }
        await store.stop(); await ReviewFixtureTransport.shared.unregister(token)
    }
}
