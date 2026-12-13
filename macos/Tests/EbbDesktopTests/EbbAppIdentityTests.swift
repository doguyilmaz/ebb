import XCTest
@testable import EbbDesktop

final class EbbAppIdentityTests: XCTestCase {
    func testVersionCheckRecognizesShippingAndDevelopmentApps() {
        for id in ["com.doguyilmaz.ebb", "com.doguyilmaz.ebb.desktop", "com.doguyilmaz.ebb.desktop.preview"] {
            XCTAssertTrue(EbbAppIdentity.isDesktopApp(id))
        }
        XCTAssertFalse(EbbAppIdentity.isDesktopApp(nil))
        XCTAssertFalse(EbbAppIdentity.isDesktopApp("com.doguyilmaz.ebb.desktopbackup"))
        XCTAssertFalse(EbbAppIdentity.isDesktopApp("com.doguyilmaz.ebb.launchqa"))
    }

    @MainActor func testOnlyReleaseImportsMissingPreferencesOnce() throws {
        let source = "test.ebb.source." + UUID().uuidString
        let target = "test.ebb.target." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: target))
        defer {
            defaults.removePersistentDomain(forName: source)
            defaults.removePersistentDomain(forName: target)
        }
        let original: [String: Any] = [
            "appearance": "dark", "showMenuBar": false, "duplicates.minimum": 100,
            "explore.mode": "Files", "explore.fileAge": -1, "apps.filter": "private",
            "NSWindow Frame Main": "old frame", "unknown": true
        ]
        defaults.setPersistentDomain(original, forName: source)
        defaults.set("light", forKey: "appearance")
        EbbAppIdentity.importPreferencesIfNeeded(for: "com.doguyilmaz.ebb.desktop.preview", defaults: defaults, source: source)
        XCTAssertNil(defaults.object(forKey: "explore.mode"))
        EbbAppIdentity.importPreferencesIfNeeded(for: "com.doguyilmaz.ebb", defaults: defaults, source: source)
        XCTAssertEqual(defaults.string(forKey: "appearance"), "light")
        XCTAssertEqual(defaults.object(forKey: "showMenuBar") as? Bool, false)
        XCTAssertEqual(defaults.integer(forKey: "duplicates.minimum"), 100)
        XCTAssertEqual(defaults.string(forKey: "explore.mode"), "Files")
        for key in ["explore.fileAge", "apps.filter", "NSWindow Frame Main", "unknown"] {
            XCTAssertNil(defaults.object(forKey: key))
        }
        defaults.removeObject(forKey: "explore.mode")
        EbbAppIdentity.importPreferencesIfNeeded(for: "com.doguyilmaz.ebb", defaults: defaults, source: source)
        XCTAssertNil(defaults.object(forKey: "explore.mode"))
        XCTAssertEqual(defaults.persistentDomain(forName: source) as NSDictionary?, original as NSDictionary)
    }
}
