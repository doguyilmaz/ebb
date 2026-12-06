import AppKit
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class ApplicationDropTests: XCTestCase {
    func testFileURLProviderSelectsTheScannedAppWithoutPlanningRemoval() async throws {
        let app = InstalledApp(name: "Example", bundleId: "com.example.app", path: "/Applications/Example.app", bytes: 100, alloc: 100, apple: false, rootOwned: false, executable: "Example")
        let suite = "ebb-drop-test-" + UUID().uuidString
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let store = EbbStore(appsState: InstalledAppsState(preferences: preferences))
        store.apps = [app]
        store.pages.loadedSections.insert(.apps)
        let done = expectation(description: "File URL received")
        let provider = NSItemProvider(object: URL(fileURLWithPath: app.path) as NSURL)
        let accepted = ApplicationDropReceiver.receive([provider]) { result in
            if case .success(let url) = result { store.openApplication(url) }
            done.fulfill()
        }
        XCTAssertTrue(accepted)
        guard accepted else { return }
        let wait = await XCTWaiter.fulfillment(of: [done], timeout: 3)
        XCTAssertEqual(wait, .completed)
        XCTAssertEqual(store.appsState.selectedPath, app.path)
        XCTAssertNil(store.reviewPlan)
    }

    func testMultipleAppsAndTextProvidersAreNotAccepted() {
        let first = NSItemProvider(object: URL(fileURLWithPath: "/Applications/First.app") as NSURL)
        let second = NSItemProvider(object: URL(fileURLWithPath: "/Applications/Second.app") as NSURL)
        XCTAssertFalse(ApplicationDropReceiver.receive([first, second]) { _ in XCTFail("Unexpected drop") })
        XCTAssertFalse(ApplicationDropReceiver.receive([NSItemProvider(object: "Text" as NSString)]) { _ in XCTFail("Unexpected drop") })
    }
}
