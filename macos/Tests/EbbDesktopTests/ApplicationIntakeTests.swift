import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class ApplicationIntakeTests: XCTestCase {
    private let app = InstalledApp(name: "Example", bundleId: "com.example.app", path: "/Applications/Example.app", bytes: 100, alloc: 100, apple: false, rootOwned: false, executable: "Example")

    func testOnlyLocalScannedApplicationPathsAreAccepted() throws {
        XCTAssertEqual(ApplicationIntake.match(URL(fileURLWithPath: app.path), apps: [app]), .found(app.path))
        XCTAssertEqual(ApplicationIntake.match(URL(fileURLWithPath: "/Applications/Missing.app"), apps: [app]), .notScanned)
        XCTAssertEqual(ApplicationIntake.match(try XCTUnwrap(URL(string: "https://example.com/Applications/Example.app")), apps: [app]), .invalid)
        XCTAssertEqual(ApplicationIntake.match(try XCTUnwrap(URL(string: "file://remote.example/Applications/Example.app")), apps: [app]), .invalid)
        XCTAssertEqual(ApplicationIntake.match(URL(fileURLWithPath: "/Applications/Example.txt"), apps: [app]), .invalid)
    }

    func testIntakeClearsTheFilterAndKeepsTheChosenAppAcrossNavigation() throws {
        let suite = "ebb-intake-test-" + UUID().uuidString
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let state = InstalledAppsState(preferences: preferences)
        state.filter = "unrelated"
        let store = EbbStore(appsState: state)
        store.apps = [app]
        store.pages.loadedSections.insert(.apps)
        store.openApplication(URL(fileURLWithPath: app.path))
        XCTAssertEqual(state.selectedPath, app.path)
        XCTAssertEqual(state.filter, "")
        XCTAssertEqual(store.section, .apps)
        XCTAssertNil(store.reviewPlan)
        store.section = .overview
        store.section = .apps
        XCTAssertEqual(state.selectedPath, app.path)
    }

    func testIncomingAppWaitsForTheScannedInventoryAndDoesNotPlanRemoval() throws {
        let suite = "ebb-intake-test-" + UUID().uuidString
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let store = EbbStore(appsState: InstalledAppsState(preferences: preferences))
        store.openApplication(URL(fileURLWithPath: app.path))
        XCTAssertNotNil(store.appsState.pendingURL)
        XCTAssertNil(store.error)
        store.apps = [app]
        store.resolvePendingApplication()
        XCTAssertEqual(store.appsState.selectedPath, app.path)
        XCTAssertNil(store.appsState.pendingURL)
        XCTAssertNil(store.reviewPlan)
    }

    func testLeavingAppsDiscardsAnUnresolvedIncomingApp() {
        let store = EbbStore()
        store.openApplication(URL(fileURLWithPath: app.path))
        XCTAssertNotNil(store.appsState.pendingURL)
        store.section = .overview
        XCTAssertNil(store.appsState.pendingURL)
    }

    func testInstallerSuggestionRequiresTheSamePathAndBundleMetadata() {
        let path = "/opt/Example.app"
        let expected = ApplicationMetadata(name: "Example", bundleId: "com.example.app", version: "1.0.0", path: path, executable: "Main")
        let same = ApplicationMetadata(name: "Example", bundleId: expected.bundleId, version: expected.version, path: path, executable: "Main", metadataRevision: "fresh")
        XCTAssertTrue(ApplicationIntake.matchesInstallerIdentity(expected, same))
        for replaced in [
            ApplicationMetadata(name: "Example", bundleId: "com.example.else", version: "1.0.0", path: path, executable: "Main"),
            ApplicationMetadata(name: "Example", bundleId: expected.bundleId, version: "2.0.0", path: path, executable: "Main"),
            ApplicationMetadata(name: "Example", bundleId: expected.bundleId, version: "1.0.0", path: path, executable: "Different"),
            ApplicationMetadata(name: "Example", bundleId: expected.bundleId, version: "1.0.0", path: path + ".app", executable: "Main")
        ] {
            XCTAssertFalse(ApplicationIntake.matchesInstallerIdentity(expected, replaced))
        }
    }

    func testConnectionResetRetiresOnlyPendingInstallerSuggestions() {
        let state = InstalledAppsState()
        let path = "/opt/Example.app"
        let url = URL(fileURLWithPath: path)
        state.pendingURL = url
        state.resetConnection()
        XCTAssertEqual(state.pendingURL, url)

        state.pendingInstallerIdentity = ApplicationMetadata(name: "Example", bundleId: "com.example.app", path: path)
        state.resetConnection()
        XCTAssertNil(state.pendingURL)
        XCTAssertNil(state.pendingInstallerIdentity)
    }

    func testChoosingMultiplePathsReservesTheWholeGroupOrLeavesItAlone() {
        let state = InstalledAppsState()
        let first = (0..<30).map { "/opt/Existing\($0).app" }
        XCTAssertTrue(state.includeChosenPaths(first))
        XCTAssertFalse(state.includeChosenPaths(["/opt/Selected.app", "/usr/local/Other.app"]))
        XCTAssertEqual(state.chosenPaths, first)
        XCTAssertTrue(state.includeChosenPaths([first[0], "/opt/Selected.app", "/opt/Selected.app"]))
        XCTAssertEqual(state.chosenPaths, first + ["/opt/Selected.app"])
    }
}
