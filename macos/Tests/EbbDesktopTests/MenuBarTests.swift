import AppKit
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class MenuBarTests: XCTestCase {
    func testSavedScanDoesNotEnableScanActionsWhileDisconnected() throws {
        let suite = "ebb-menu-test-" + UUID().uuidString
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        preferences.set(false, forKey: "showMenuBar")
        let store = EbbStore()
        store.status = Status(version: "0.5.0", scan: ScanState(running: false), last: Meta(id: "saved", time: "2026-11-13T12:00:00Z", root: "/scan", free: 1234), defaultRoot: "/scan", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        let controller = EbbMenuBarController(store: store, preferences: preferences)
        defer { controller.invalidate() }
        let menu = NSMenu()
        controller.menuNeedsUpdate(menu)
        XCTAssertFalse(try XCTUnwrap(menu.item(withTitle: "Scan every folder")).isEnabled)
        XCTAssertFalse(try XCTUnwrap(menu.item(withTitle: "Check for changes")).isEnabled)
        let summary = try XCTUnwrap(menu.items.first { $0.title.contains("at last scan") })
        XCTAssertFalse(summary.isEnabled)
    }

    func testMenuControllerDoesNotRetainTheWorkspaceStore() throws {
        let suite = "ebb-menu-test-" + UUID().uuidString
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        preferences.set(false, forKey: "showMenuBar")
        weak var released: EbbStore?
        var controller: EbbMenuBarController?
        do {
            let store = EbbStore()
            released = store
            controller = EbbMenuBarController(store: store, preferences: preferences)
        }
        XCTAssertNil(released)
        controller?.invalidate()
    }
}
