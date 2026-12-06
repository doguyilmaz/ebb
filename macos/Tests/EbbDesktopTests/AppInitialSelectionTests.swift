import Combine
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class AppInitialSelectionTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Archive", bundleId: "org.example.Archive", path: "/Applications/Archive.app")
    private let named = "/Users/sample/Library/Application Support/Archive"
    private let identified = "/Users/sample/Library/Preferences/org.example.Archive.plist"

    private func report(missing: Bool = false, sharedName: Bool = false) -> ApplicationInspectionReport {
        ApplicationInspectionReport(application: app, locations: [
            .init(path: app.path, role: "application", state: "measured", bytes: 100, alloc: 100),
            .init(path: named, relation: "name", shared: sharedName, role: "data", state: "measured", bytes: 50, alloc: 50,
                  observationRevision: "measured-archive-support"),
            .init(path: identified, relation: "identifier", role: "data", state: "measured", bytes: 10, alloc: 10),
            .init(path: "/Users/sample/Library/Application Support/Known/Archive", relation: "documented", role: "data", state: "measured", bytes: 20, alloc: 20),
            .init(path: "/Users/sample/Library/Caches/Unknown", relation: "future-rule", role: "data", state: "measured", bytes: 30, alloc: 30),
            .init(path: "/Users/sample/Library/Group Containers/shared", relation: "identifier", shared: true, role: "data", state: "measured", bytes: 40, alloc: 40),
            .init(path: "/Users/sample/Library/Preferences/uncertain", relation: "identifier", uncertain: true, role: "data", state: "measured", bytes: 40, alloc: 40),
            .init(path: "/Users/sample/Library/Caches/unmeasured", relation: "identifier", role: "data", state: "kept"),
            .init(path: "/Applications/Another.app", role: "application", state: "measured", bytes: 5, alloc: 5)
        ], complete: false, applicationMissing: missing)
    }

    func testOnlyTheAppIsSelectedUntilTheUserChoosesRelatedFiles() {
        let inventory = AppFileInventory(report: report())
        XCTAssertEqual(inventory.initialSelection, [app.path])
        XCTAssertEqual(AppSelectionPreset.applicationAndData.paths(in: inventory),
            [app.path, identified, "/Users/sample/Library/Application Support/Known/Archive"])
        XCTAssertTrue(inventory.removablePaths.contains(named), "Name associations stay available for deliberate review")
        XCTAssertFalse(inventory.resetPaths.contains(named))
        XCTAssertTrue(inventory.removablePaths.contains("/Users/sample/Library/Caches/Unknown"))
        XCTAssertFalse(inventory.cachePaths.contains("/Users/sample/Library/Caches/Unknown"))
        XCTAssertFalse(inventory.initialSelection.contains("/Applications/Another.app"))
        XCTAssertFalse(inventory.ordinarySelection.contains("/Applications/Another.app"))
        XCTAssertTrue(AppFileInventory(report: report(missing: true)).initialSelection.isEmpty)
    }

    func testSavedInventoryStartsWithOnlyTheBundleButPreservesExplicitChoices() {
        let saved = InstalledApp(name: app.name, bundleId: app.bundleId, path: app.path, bytes: 100, alloc: 100, apple: false, rootOwned: false, executable: "Archive", leftovers: [.init(path: named, bytes: 50, alloc: 50)])
        let state = AppRemovalState(app: saved)
        XCTAssertEqual(state.selected, [app.path])
        XCTAssertFalse(state.inventory.resetPaths.contains(named))
        XCTAssertEqual(state.inventory.file(at: named)?.evidence.title, "Matches the app name")
        let explicit = AppRemovalState(app: saved, selection: [named, "/unrelated"])
        XCTAssertEqual(explicit.selected, [named])
        explicit.update(saved); XCTAssertEqual(explicit.selected, [named])
    }

    func testSavedBulkChoicesKeepNameMatchesSeparateFromIdentifierMatches() throws {
        let root = "/Users/sample/Library"
        let named = [root + "/Application Support/Archive", root + "/Caches/archive editor", root + "/Logs/ARCHIVE"]
        let cache = root + "/Caches/org.example.Archive"
        let targets = (named + [cache]).map { Target(path: $0, bytes: 64, alloc: 4096) }
        let saved = InstalledApp(name: "Archive", bundleId: "org.example.Archive", path: "/Applications/Archive Editor.app",
                                 bytes: 100, alloc: 4096, apple: false, rootOwned: false, executable: "Archive", leftovers: targets)
        let files = AppFileInventory(app: saved)
        XCTAssertEqual(files.cachePaths, [cache])
        XCTAssertEqual(files.ordinarySelection, [saved.path, cache])
        for path in named {
            let node = try XCTUnwrap(files.file(at: path))
            XCTAssertEqual(files.changingSelection([], file: node, included: true), [path])
            XCTAssertTrue(node.groupSelectionPaths.isEmpty)
        }
    }

    func testLiveDefaultsStayNarrowAndManualNameSelectionSurvivesARecheck() async throws {
        let state = AppInspectionState(), client = AppInspectionFixtureClient(report: report())
        try await inspect(state, client: client)
        XCTAssertEqual(state.selected, [app.path])
        XCTAssertFalse(state.selected.contains(named))
        state.selected = [named]
        try await inspect(state, client: client)
        XCTAssertEqual(state.selected, [named], "An explicit choice is retained; defaults are not reapplied")
        let protected = AppInspectionFixtureClient(report: report(sharedName: true))
        try await inspect(state, client: protected)
        XCTAssertTrue(state.selected.isEmpty, "A newly shared location cannot retain selection")
        await state.stop()
    }

    private func inspect(_ state: AppInspectionState, client: AppInspectionFixtureClient) async throws {
        let ready = expectation(description: "A new owned app inspection completes")
        var started = false
        let observation = state.$phase.sink { phase in
            if phase.isBusy { started = true }
            if started, phase.ready != nil { ready.fulfill() }
        }
        state.inspect(app, client: client, paths: [])
        await fulfillment(of: [ready], timeout: 5)
        observation.cancel()
        XCTAssertNotNil(state.phase.ready)
    }
}
