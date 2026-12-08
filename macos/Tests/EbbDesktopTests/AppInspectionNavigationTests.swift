import Combine
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class AppInspectionNavigationTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Studio", bundleId: "com.example.Studio", path: "/Applications/Studio.app")

    private func checked(_ store: EbbStore, client: AppInspectionFixtureClient) async throws {
        let finished = expectation(description: "Checked app files")
        let subscription = store.appInspection.$phase.dropFirst().sink {
            if case .ready = $0 { finished.fulfill() }
        }
        store.appInspection.inspect(app, client: client, paths: [])
        await fulfillment(of: [finished], timeout: 10)
        subscription.cancel()
        XCTAssertNotNil(store.appInspection.phase.ready)
    }

    func testSwitchingTabsBetweenIdleChecksDoesNotRepublishInspectionState() async {
        let store = EbbStore()
        store.section = .apps
        var publications = 0
        let subscription = store.appInspection.objectWillChange.sink { publications += 1 }
        for page in [AppsPage.updates, .leftovers, .library, .updates] {
            store.showAppsPage(page)
            await store.appInspection.cancel().value
        }
        XCTAssertEqual(publications, 0)
        subscription.cancel()
        await store.stop()
    }

    func testDraftDoesNotMoveToANewFilesystemSpelling() async throws {
        let store = EbbStore()
        let base = "/Fixture/Library/Caches/"
        let original = base + "caf\u{00e9}", replacement = base + "cafe\u{0301}"
        XCTAssertEqual(original, replacement)
        func report(_ path: String) -> ApplicationInspectionReport {
            .init(application: app, locations: [.init(path: path, relation: "identifier", role: "data",
                  state: "measured", bytes: 1, alloc: 1, observationRevision: "same-revision")], complete: true)
        }
        let client = AppInspectionFixtureClient(report: report(original))
        try await checked(store, client: client)
        let initial = try XCTUnwrap(store.appInspection.phase.ready)
        let binding = store.appInspection.selectionBinding(for: initial.id, canEdit: { true })
        binding.wrappedValue = [replacement]
        XCTAssertTrue(store.appInspection.selected.isEmpty)
        binding.wrappedValue = [original]
        XCTAssertTrue(store.appInspection.selected.containsExactPath(original))
        await store.appInspection.cancel().value
        await client.setReport(report(replacement))
        try await checked(store, client: client)
        let ready = try XCTUnwrap(store.appInspection.phase.ready)
        XCTAssertTrue(store.appInspection.selected.isEmpty)
        XCTAssertEqual(ready.clearedSelections.count, 1)
        XCTAssertTrue(ready.clearedSelections.first?.path.utf8.elementsEqual(original.utf8) == true)
        await store.stop()
    }

    func testLeavingLargeReportRetainsOnlySelectedFilesOnReturn() async throws {
        let store = EbbStore()
        let locations = (0..<4096).map { index in
            ApplicationInspectionLocation(path: "/Fixture/Library/Caches/studio-\(index)", relation: "identifier",
                role: "data", state: "measured", bytes: 1, alloc: 1, observationRevision: "file-\(index)")
        }
        let client = AppInspectionFixtureClient(report: .init(application: app, locations: locations, complete: true))
        let paths: Set<String> = [locations[1800].path, locations[4095].path]
        let repeats = ProcessInfo.processInfo.environment["EBB_MEASURE_APP_NAVIGATION"] == "1" ? 10 : 1
        store.section = .apps
        for iteration in 0..<repeats {
            store.showAppsPage(.library)
            try await checked(store, client: client)
            if iteration > 0 { XCTAssertEqual(store.appInspection.selected, paths) }
            store.appInspection.selected = paths
            let idle = expectation(description: "Retired app check")
            let subscription = store.appInspection.$phase.dropFirst().sink { if case .idle = $0 { idle.fulfill() } }
            let start = ProcessInfo.processInfo.systemUptime
            store.showAppsPage(.updates)
            let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
            if repeats > 1 { print("APP_TAB_DISPATCH_MS", iteration, elapsed) }
            await fulfillment(of: [idle], timeout: 5)
            subscription.cancel()
        }
        store.showAppsPage(.library)
        try await checked(store, client: client)
        XCTAssertEqual(store.appInspection.selected, paths)
        await store.stop()
    }
}
