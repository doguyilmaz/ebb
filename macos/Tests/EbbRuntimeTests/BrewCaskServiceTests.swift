import Darwin
import XCTest
@testable import EbbRuntime

final class BrewCaskServiceTests: XCTestCase {
    func testCaskMetadataPreservesExplicitCustomTargetsAndRealBundleVersions() throws {
        let path = "/Volumes/Owned Apps/İstanbul 東京/Studio.app"
        let inventory = try BrewInventory.decode(BrewCaskFixture.data(paths: [path], selfUpdating: true), executable: "/owned/bin/brew")
        let package = try XCTUnwrap(inventory.packages.first)
        XCTAssertTrue(package.canUpgrade); XCTAssertEqual(package.cask?.applicationPaths, [path]); XCTAssertEqual(package.cask?.bundleVersion, "1.0.0")
        XCTAssertEqual(inventory.updates.count, 1); XCTAssertEqual(package.status, "Update reported · own updater")
    }
    func testUnknownAppLocationsAndMissingChecksumStayReadableButCannotExecute() throws {
        for target in ["Studio.app", "/Applications/Studio.plugin", "/Applications/Bad\0.app"] {
            let package = try XCTUnwrap(BrewInventory.decode(BrewCaskFixture.data(paths: [target]), executable: "/owned/brew").packages.first)
            XCTAssertFalse(package.canUpgrade); XCTAssertEqual(package.cask?.locationsComplete, false)
        }
        for checksum in [nil, "no_check", "short", String(repeating: "z", count: 64)] {
            let package = try XCTUnwrap(BrewInventory.decode(BrewCaskFixture.data(checksum: checksum), executable: "/owned/brew").packages.first)
            XCTAssertFalse(package.canUpgrade)
        }
    }
    func testFontPluginAndInstallerCasksRetainTheirArtifactScopeWithoutInventingApps() throws {
        let data = try BrewCaskFixture.data(extra: [["font": ["Owned.otf"], "target": "/Library/Fonts/Owned.otf"], ["pkg": ["Installer.pkg"]], ["postflight": NSNull()]])
        let package = try XCTUnwrap(BrewInventory.decode(data, executable: "/owned/brew").packages.first)
        XCTAssertTrue(package.canUpgrade); XCTAssertEqual(package.cask?.applicationPaths, []); XCTAssertTrue(package.cask?.usesInstaller == true && package.cask?.usesScripts == true)
    }
    func testReviewedCaskUsesNamedNoQuitChecksumCommandAndKeepsFixtureBytes() async throws {
        let root = try BrewCaskFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let app = try BrewCaskFixture.app(root), file = app.appendingPathComponent("Contents/Info.plist"), before = try Data(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        let data = try BrewCaskFixture.data(paths: [app.path]), recorder = BrewCommandRecorder([try BrewCaskFixture.data(paths: [app.path])])
        let service = BrewService(executable: "/owned/bin/brew", home: root.path, execute: recorder.run)
        let package = try XCTUnwrap(BrewInventory.decode(data, executable: "/owned/bin/brew").packages.first)
        let review = try await service.prepare(package: package)
        XCTAssertEqual(review.applications.first?.version, "1.0.0"); XCTAssertEqual(review.applications.first?.bundleID, "com.example.ebb-owned-studio")
        _ = try await service.perform(review)
        let calls = await recorder.calls
        XCTAssertEqual(calls.map(\.arguments), [["info", "--json=v2", "--installed", "--cask"], ["upgrade", "--cask", "--no-quit", "--require-sha", "owned-studio"], ["info", "--json=v2", "--installed"]])
        XCTAssertEqual(calls[1].environment["HOMEBREW_NO_UPGRADE_QUIT_CASKS"], "1"); XCTAssertEqual(calls[1].environment["HOMEBREW_NO_SUDO"], "1")
        XCTAssertEqual(try Data(contentsOf: file), before)
    }
    func testChangedAppPlistRequiresAReviewEvenWhenHomebrewResponseDidNotChange() async throws {
        let root = try BrewCaskFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let app = try BrewCaskFixture.app(root), data = try BrewCaskFixture.data(paths: [app.path]), recorder = BrewCommandRecorder([try BrewCaskFixture.data(paths: [app.path])])
        let service = BrewService(executable: "/owned/brew", home: root.path, execute: recorder.run)
        let review = try await service.prepare(package: XCTUnwrap(BrewInventory.decode(data, executable: "/owned/brew").packages.first))
        _ = try BrewCaskFixture.app(root, version: "1.1.0")
        do { _ = try await service.perform(review); XCTFail("Changed bundle") } catch BrewError.staleReview {}
        let calls = await recorder.calls; XCTAssertEqual(calls.count, 1)
    }
    func testAReplacedAppAliasCannotReuseTheOldReview() async throws {
        let root = try BrewCaskFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let original = try BrewCaskFixture.app(root, name: "Original"), replacement = try BrewCaskFixture.app(root, name: "Replacement"), alias = root.appendingPathComponent("Alias.app")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: original)
        let data = try BrewCaskFixture.data(paths: [alias.path]), recorder = BrewCommandRecorder([try BrewCaskFixture.data(paths: [alias.path])])
        let service = BrewService(executable: "/owned/brew", home: root.path, execute: recorder.run)
        let review = try await service.prepare(package: XCTUnwrap(BrewInventory.decode(data, executable: "/owned/brew").packages.first))
        try FileManager.default.removeItem(at: alias); try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: replacement)
        do { _ = try await service.perform(review); XCTFail("Changed alias") } catch BrewError.staleReview {}
    }
    func testRunningBundleIDPreventsMutationEvenWithoutAReportedRunningPath() async throws {
        let root = try BrewCaskFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let app = try BrewCaskFixture.app(root), data = try BrewCaskFixture.data(paths: [app.path]), recorder = BrewCommandRecorder([try BrewCaskFixture.data(paths: [app.path])])
        let service = BrewService(executable: "/owned/brew", home: root.path, execute: recorder.run, runningApplications: { [BrewRunningApplication(path: nil, bundleID: "com.example.ebb-owned-studio", name: "Owned Studio")] })
        let review = try await service.prepare(package: XCTUnwrap(BrewInventory.decode(data, executable: "/owned/brew").packages.first))
        do { _ = try await service.perform(review); XCTFail("Running app") } catch BrewError.applicationRunning(let name) { XCTAssertEqual(name, "Owned Studio") }
        let calls = await recorder.calls; XCTAssertEqual(calls.count, 1)
    }
    func testBundleMatcherIncludesNestedHelpersAndAliasesWithoutMatchingPrefixSiblings() throws {
        let root = try BrewCaskFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let app = try BrewCaskFixture.app(root), value = try XCTUnwrap(BrewApplicationReader.read([app.path]).first)
        XCTAssertTrue(value.matches(BrewRunningApplication(path: nil, executablePath: app.path + "/Contents/Helpers/Agent", bundleID: nil, name: "Helper")))
        XCTAssertTrue(value.matches(BrewRunningApplication(path: nil, bundleID: value.bundleID, name: "Alias")))
        XCTAssertFalse(value.matches(BrewRunningApplication(path: app.path + "-old", bundleID: nil, name: "Other")))
        XCTAssertFalse(value.matches(BrewRunningApplication(path: nil, bundleID: nil, name: "Unknown")))
    }
    func testMissingAppCanBeReviewedButItsAppearanceInvalidatesThatReview() async throws {
        let root = try BrewCaskFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let app = root.appendingPathComponent("Owned Studio.app"), data = try BrewCaskFixture.data(paths: [app.path]), recorder = BrewCommandRecorder([try BrewCaskFixture.data(paths: [app.path])])
        let service = BrewService(executable: "/owned/brew", home: root.path, execute: recorder.run)
        let review = try await service.prepare(package: XCTUnwrap(BrewInventory.decode(data, executable: "/owned/brew").packages.first))
        XCTAssertEqual(review.applications.first?.present, false)
        _ = try BrewCaskFixture.app(root)
        do { _ = try await service.perform(review); XCTFail("Missing target changed") } catch BrewError.staleReview {}
    }
    func testUnreadableMalformedAndNonRegularBundlePlistsFailBeforeMutation() throws {
        let root = try BrewCaskFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let app = try BrewCaskFixture.app(root), plist = app.appendingPathComponent("Contents/Info.plist")
        try Data("not a plist".utf8).write(to: plist); XCTAssertThrowsError(try BrewApplicationReader.read([app.path]))
        try Data(repeating: 0, count: 1_048_577).write(to: plist); XCTAssertThrowsError(try BrewApplicationReader.read([app.path]))
        try FileManager.default.removeItem(at: plist); XCTAssertEqual(mkfifo(plist.path, 0o600), 0)
        XCTAssertThrowsError(try BrewApplicationReader.read([app.path]))
    }
}
