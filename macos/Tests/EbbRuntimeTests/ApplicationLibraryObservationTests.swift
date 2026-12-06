import CoreServices
import Foundation
import XCTest
@testable import EbbRuntime

final class ApplicationLibraryObservationTests: XCTestCase {
    func testNativeOwnedFolderDeliversBundleChangeAndStopsItsStream() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-library-watch-" + UUID().uuidString).resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let observation = try await ApplicationLibraryObservation.open(paths: [root.path])
        let changed = expectation(description: "Native FSEvents callback reaches the bounded stream")
        let native = Task {
            for await event in observation.changes {
                if case .changed = event { changed.fulfill(); return }
            }
        }
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Owned.app/Contents"), withIntermediateDirectories: true)
        try Data("Owned metadata fixture".utf8).write(to: root.appendingPathComponent("Owned.app/Contents/Info.plist"))
        await fulfillment(of: [changed], timeout: 8)
        await observation.stop(); await native.value
        var iterator = observation.changes.makeAsyncIterator()
        let after = await iterator.next(); XCTAssertNil(after)
        await observation.stop()
    }
    func testAReplacedRootAndARetargetedAliasInvalidateRetainedCoverage() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("ebb-watch-identity-" + UUID().uuidString)
        let apps = root.appendingPathComponent("Applications"), moved = root.appendingPathComponent("Earlier")
        let alias = root.appendingPathComponent("Shortcut"), outside = root.appendingPathComponent("Other")
        try fm.createDirectory(at: apps, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        try fm.createDirectory(at: outside, withIntermediateDirectories: false)
        try fm.createSymbolicLink(at: alias, withDestinationURL: apps)
        let observation = try await ApplicationLibraryObservation.open(paths: [apps.path, alias.path])
        let initial = await observation.coversCurrentDirectories()
        XCTAssertTrue(initial)
        try fm.removeItem(at: alias)
        try fm.createSymbolicLink(at: alias, withDestinationURL: outside)
        let retargeted = await observation.coversCurrentDirectories()
        XCTAssertFalse(retargeted)
        try fm.removeItem(at: alias)
        try fm.createSymbolicLink(at: alias, withDestinationURL: apps)
        try fm.moveItem(at: apps, to: moved)
        try fm.createDirectory(at: apps, withIntermediateDirectories: false)
        let replaced = await observation.coversCurrentDirectories()
        XCTAssertFalse(replaced)
        await observation.stop()
        let stopped = await observation.coversCurrentDirectories()
        XCTAssertFalse(stopped)
    }
    func testMissingLocationsAreExplicitAndAlreadyCancelledOpenCannotStart() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-library-watch-" + UUID().uuidString).resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let apps = root.appendingPathComponent("Apps"), missing = root.appendingPathComponent("missing").path
        try FileManager.default.createDirectory(at: apps, withIntermediateDirectories: true)
        let observation = try await ApplicationLibraryObservation.open(paths: [apps.path, apps.appendingPathComponent("covered-missing.app").path, missing])
        XCTAssertEqual(observation.omittedPaths, [missing]); await observation.stop()
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await ApplicationLibraryObservation.open(paths: [root.path])
        }
        do { let unexpected = try await cancelled.value; await unexpected.stop(); XCTFail("Already cancelled open") }
        catch is CancellationError {}
        for paths in [[], ["/"], ["relative"], ["/a/../b"], ["/a/./b"], ["/a//b"], ["/a/"], [String(repeating: "/a", count: 3000)]] {
            do { let unexpected = try await ApplicationLibraryObservation.open(paths: paths); await unexpected.stop(); XCTFail("Unbounded or non-plain locations") }
            catch ApplicationLibraryWatchError.locations {}
        }
    }
    func testExistingPrivateTemporaryAliasRemainsAValidNativeWatchRoot() async throws {
        let raw = "/private/tmp/ebb-library-watch-alias-" + UUID().uuidString
        let root = URL(fileURLWithPath: raw)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        XCTAssertNotEqual(root.standardizedFileURL.path, raw, "This fixture must exercise Foundation's existing alias normalization")
        let observation = try await ApplicationLibraryObservation.open(paths: [raw])
        XCTAssertTrue(observation.omittedPaths.isEmpty)
        var iterator = observation.changes.makeAsyncIterator()
        let initial = await iterator.next(); XCTAssertEqual(initial, .initial)
        await observation.stop()
        let ended = await iterator.next(); XCTAssertNil(ended)
    }
    func testEventFilteringIgnoresOrdinaryDownloadsAndAcceptsBundleAndVendorChanges() {
        let roots = ["/owned/Apps", "/owned/Downloads"]
        let file = UInt32(kFSEventStreamEventFlagItemIsFile | kFSEventStreamEventFlagItemModified)
        let directory = UInt32(kFSEventStreamEventFlagItemIsDir | kFSEventStreamEventFlagItemCreated)
        XCTAssertFalse(ApplicationLibraryWatchReceiver.affectsCatalogue(path: "/owned/Downloads/movie.mov", flags: file, roots: roots))
        XCTAssertFalse(ApplicationLibraryWatchReceiver.affectsCatalogue(path: "/owned/Downloads/nested/other", flags: directory, roots: roots))
        XCTAssertTrue(ApplicationLibraryWatchReceiver.affectsCatalogue(path: "/owned/Apps/Studio.APP/Contents/Info.plist", flags: file, roots: roots))
        XCTAssertTrue(ApplicationLibraryWatchReceiver.affectsCatalogue(path: "/owned/Apps/Vendor", flags: directory, roots: roots))
    }
    func testDroppingTheOwnerClosesASeparatelyRetainedChangeSequence() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-library-watch-" + UUID().uuidString).resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        var observation: ApplicationLibraryObservation? = try await ApplicationLibraryObservation.open(paths: [root.path])
        let changes = try XCTUnwrap(observation?.changes)
        weak let released = observation
        let ended = expectation(description: "Owner release stops and finishes the native stream")
        let consuming = Task { for await _ in changes {}; ended.fulfill() }
        observation = nil
        XCTAssertNil(released)
        await fulfillment(of: [ended], timeout: 2)
        consuming.cancel(); await consuming.value
    }
}
