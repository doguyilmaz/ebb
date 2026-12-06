import EbbCore
import Foundation
import XCTest
@testable import EbbRuntime

final class ApplicationInstallerReceiptReaderTests: XCTestCase {
    func testCombinesOnlyExactMatchesAndRetainsEachCheckedLocation() async throws {
        let (directory, app) = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let probe = ReceiptQueries()
        let reader = ApplicationInstallerReceiptReader { path in
            await probe.append(path)
            let same: [String: Any] = ["pkgid": "org.example.installer", "pkg-version": "2.4", "install-time": 1_795_000_000]
            let metadataOnly: [String: Any] = ["pkgid": "org.example.metadata"]
            return try Self.response(path, entries: path == app.path ? [same, same] : [same, metadataOnly])
        }
        let report = try await reader.read(app)
        let paths = await probe.paths
        XCTAssertEqual(paths, [app.path, app.path + "/Contents/Info.plist"])
        XCTAssertEqual(report.checkedLocations, [.bundle, .metadata])
        XCTAssertTrue(report.isComplete)
        XCTAssertEqual(report.receipts.map(\.packageID), ["org.example.installer", "org.example.metadata"])
        XCTAssertEqual(report.receipts[0].locations, [.bundle, .metadata])
        XCTAssertEqual(report.receipts[0].version, "2.4")
        XCTAssertEqual(report.receipts[0].installedAt, Date(timeIntervalSince1970: 1_795_000_000))
        XCTAssertEqual(report.receipts[1].locations, [.metadata])
    }

    func testMismatchedPathBecomesPartialAndAnEmptyExactResponseIsComplete() async throws {
        let (directory, app) = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let partial = ApplicationInstallerReceiptReader { path in
            if path == app.path { return try Self.response(path, entries: []) }
            return try Self.response(path + ".different", entries: [["pkgid": "org.example.unrelated"]])
        }
        let report = try await partial.read(app)
        XCTAssertEqual(report.checkedLocations, [.bundle])
        XCTAssertTrue(report.receipts.isEmpty)
        XCTAssertFalse(report.isComplete)

        let complete = ApplicationInstallerReceiptReader { try Self.response($0, entries: []) }
        let empty = try await complete.read(app)
        XCTAssertTrue(empty.isComplete)
        XCTAssertTrue(empty.receipts.isEmpty)
    }

    func testAReplacedBundleIdentityCannotPublishTheEarlierReceipt() async throws {
        let (directory, app) = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let reader = ApplicationInstallerReceiptReader { path in
            if path.hasSuffix("/Info.plist") {
                try Self.metadata("org.example.different").write(to: URL(fileURLWithPath: path), options: .atomic)
            }
            return try Self.response(path, entries: [["pkgid": "org.example.installer"]])
        }
        do {
            _ = try await reader.read(app)
            XCTFail("A different bundle replaced the checked app")
        } catch ApplicationArchitectureError.changed {}
    }

    func testRejectsTheWrongSelectedIdentityBeforeQueryingAnyReceipt() async throws {
        let (directory, app) = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let probe = ReceiptQueries()
        let reader = ApplicationInstallerReceiptReader { path in
            await probe.append(path)
            return try Self.response(path, entries: [])
        }
        let stale = ApplicationMetadata(name: app.name, bundleId: "org.example.stale", path: app.path)
        do {
            _ = try await reader.read(stale)
            XCTFail("A different app identity was accepted")
        } catch ApplicationArchitectureError.changed {}
        let paths = await probe.paths
        XCTAssertTrue(paths.isEmpty)
    }

    func testUnreadableResponseDoesNotBecomeAnEmptyResult() async throws {
        let (directory, app) = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let reader = ApplicationInstallerReceiptReader { path in
            try Self.response(path, entries: [["pkgid": "org.example.invalid\nrow"]])
        }
        do {
            _ = try await reader.read(app)
            XCTFail("Unreadable installer metadata was presented as a checked source")
        } catch {}
    }

    func testCancellingABusyLookupDoesNotQueryAnotherLocation() async throws {
        let (directory, app) = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (started, signal) = AsyncStream<String>.makeStream()
        let probe = ReceiptQueries()
        let reader = ApplicationInstallerReceiptReader { path in
            await probe.append(path)
            signal.yield(path)
            try await Task.sleep(for: .seconds(10))
            return try Self.response(path, entries: [])
        }
        let task = Task {
            defer { signal.finish() }
            return try await reader.read(app)
        }
        defer { task.cancel() }
        var paths = started.makeAsyncIterator()
        let firstPath = await paths.next()
        XCTAssertEqual(firstPath, app.path)
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("A cancelled lookup returned an installer report")
        } catch is CancellationError {}
        let queries = await probe.paths
        XCTAssertEqual(queries, [app.path])
    }

    private func fixture() throws -> (URL, ApplicationMetadata) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let app = directory.appendingPathComponent("Studio — İstanbul 東京.app")
        let contents = app.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        try Self.metadata("org.example.studio").write(to: contents.appendingPathComponent("Info.plist"))
        return (directory, ApplicationMetadata(name: "Studio", bundleId: "org.example.studio", version: "1.0.0", path: app.path, executable: "Studio"))
    }

    private static func metadata(_ identifier: String) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": identifier,
            "CFBundleExecutable": "Studio", "CFBundleShortVersionString": "1.0.0"], format: .xml, options: 0)
    }

    private static func response(_ path: String, entries: [[String: Any]]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: ["path": path, "path-info": entries], format: .xml, options: 0)
    }
}

private actor ReceiptQueries {
    private(set) var paths: [String] = []
    func append(_ path: String) { paths.append(path) }
}
