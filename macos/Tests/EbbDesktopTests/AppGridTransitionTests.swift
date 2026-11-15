import AppKit
import Combine
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppGridTransitionTests: XCTestCase {
    func testSwitchingNativeLayoutsPreservesTheReadyInspectionAndItsOutline() async throws {
        let token = "ebb.app-grid-transition.\(UUID())"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: token))
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let store = EbbStore(appsState: InstalledAppsState(preferences: preferences))
        let app = ApplicationMetadata(name: "Studio", bundleId: "com.example.Studio", path: "/owned/Studio.app")
        let inspector = AppInspectionFixtureClient()
        let ready = expectation(description: "Initial owned fixture inspection")
        let observation = store.appInspection.$phase.sink { if $0.ready != nil { ready.fulfill() } }
        store.appInspection.inspect(app, client: inspector, paths: [])
        await fulfillment(of: [ready], timeout: 2); observation.cancel()
        let result = try XCTUnwrap(store.appInspection.phase.ready)
        store.connection = .ready(client); store.section = .apps; store.engineCapabilities = ["direct-app-inspection-v1"]
        store.pages.loadedSections.insert(.apps)
        store.appsState.replaceCatalogue(.init(apps: [app], complete: true))
        store.appInspection.selected = []
        let listing = store.appsState.listing
        let (host, window) = AppLibraryFixture.mount(InstalledAppsView(store: store, activity: AppActivity(runningPaths: [])))
        defer { window.contentView = nil; session.invalidateAndCancel(); preferences.removePersistentDomain(forName: token) }
        let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSOutlineView }.first)
        for layout in [AppLibraryLayout.icons, .list, .icons, .list] {
            store.appsState.layout = layout; host.layoutSubtreeIfNeeded()
            XCTAssertTrue(AppLibraryFixture.views(host).compactMap { $0 as? NSOutlineView }.first === outline)
            XCTAssertEqual(AppLibraryFixture.views(host).contains { $0 is InstalledAppsGridView }, layout == .icons)
            XCTAssertEqual(store.appsState.selectedPath, app.path)
            XCTAssertEqual(store.appInspection.phase.ready?.id, result.id)
            XCTAssertTrue(store.appInspection.selected.isEmpty); XCTAssertTrue(store.appsState.listing === listing)
        }
        let changed = expectation(description: "Layout alone cannot restart inspection")
        changed.isInverted = true
        let monitor = store.appInspection.$phase.dropFirst().sink { _ in changed.fulfill() }
        await fulfillment(of: [changed], timeout: 0.15); monitor.cancel()
        let writes = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertTrue(writes.isEmpty)
        await store.stop(); await ReviewFixtureTransport.shared.unregister(token)
    }
}
