import EbbCore
import Foundation
import XCTest
@testable import EbbRuntime

final class ApplicationInstallerDiscoveryTests: XCTestCase {
    func testCombinesInstallBaseAndManifestPathsAndVerifiesOnlyOuterLiveApps() async throws {
        let parent = try fixture()
        defer { try? FileManager.default.removeItem(at: parent) }
        let root = parent.appendingPathComponent("opt")
        let studio = root.appendingPathComponent("Vendor/Studio 東京.app")
        let directlyInstalled = root.appendingPathComponent("Terminal.app")
        try Self.makeApp(studio, name: "Studio", identifier: "com.example.studio")
        try Self.makeApp(directlyInstalled, name: "Terminal", identifier: "com.example.terminal")
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("Linked.app"), withDestinationURL: studio)
        let outside = parent.appendingPathComponent("External.app")
        try Self.makeApp(outside, name: "External", identifier: "com.example.external")

        let reads = InstallerDiscoveryCalls()
        let finder = ApplicationInstallerDiscovery(roots: [root.path]) { [base = root.path] args, _, _ in
            await reads.append(args)
            let ids = ["com.example.studio", "com.example.terminal", "com.example.regular", "com.apple.pkg.Base", "com.example.studio"]
            if args == ["--pkgs-plist"] { return try Self.plist(ids) }
            let id = args[1]
            let location = id == ids[2] ? "Applications" : id == ids[1] ? base + "/Terminal.app" : String(base.dropFirst())
            let paths = id == ids[0] ? [
                "./Vendor/Studio 東京.app/Contents/Helpers/Internal.app",
                "Vendor/Studio 東京.app/Contents/Info.plist", "Linked.app", "Gone.app", "../External.app",
                "Untrusted\n/Terminal.app", "/Terminal.app"
            ] : []
            return try Self.response(id, location: location, paths: args[0] == "--export-plist" ? paths : nil)
        }
        let result = try await finder.find()
        XCTAssertEqual(result.apps.map(\.path), [studio.path, directlyInstalled.path])
        XCTAssertEqual(result.totalReceipts, 3)
        XCTAssertEqual(result.checkedReceipts, 3)
        XCTAssertEqual(result.uncheckedPaths, 2)
        XCTAssertTrue(result.isComplete)
        let calls = await reads.calls
        XCTAssertFalse(calls.contains(["--export-plist", "com.example.regular"]))
        XCTAssertFalse(calls.joined().contains("com.apple.pkg.Base"))
    }

    func testMismatchedVolumeOrManifestCannotBeReportedAsAnEmptyCompleteSearch() async throws {
        let ids = ["com.example.volume", "com.example.replaced", "--learn"]
        let root = "/opt"
        let finder = ApplicationInstallerDiscovery(roots: [root]) { args, _, _ in
            if args == ["--pkgs-plist"] { return try Self.plist(ids) }
            let id = args[1]
            if id == ids[0] { return try Self.response(id, volume: "/Volumes/Old", location: root) }
            switch args[0] {
            case "--export-plist": return try Self.response(id, location: "/usr/local", paths: [])
            default: return try Self.response(id, location: root)
            }
        }
        let result = try await finder.find()
        XCTAssertEqual(result.totalReceipts, 3)
        XCTAssertEqual(result.checkedReceipts, 0)
        XCTAssertTrue(result.apps.isEmpty)
        XCTAssertFalse(result.isComplete)
    }

    func testCancellationWhileCheckingAReceiptStopsBeforeExportOrPublication() async throws {
        let (started, signal) = AsyncStream<[String]>.makeStream()
        let finder = ApplicationInstallerDiscovery(roots: ["/opt"]) { args, _, _ in
            if args == ["--pkgs-plist"] { return try Self.plist(["com.example.one"]) }
            signal.yield(args)
            try await Task.sleep(for: .seconds(10))
            return try Self.response("com.example.one", location: "opt")
        }
        let task = Task {
            defer { signal.finish() }
            return try await finder.find()
        }
        defer { task.cancel() }
        var calls = started.makeAsyncIterator()
        let first = await calls.next()
        XCTAssertEqual(first, ["--pkg-info-plist", "com.example.one"])
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("A cancelled search published a result")
        } catch is CancellationError {}
        let next = await calls.next()
        XCTAssertNil(next)
    }

    private func fixture() throws -> URL {
        let path = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
        return path
    }

    private static func makeApp(_ path: URL, name: String, identifier: String) throws {
        let contents = path.appendingPathComponent("Contents")
        let bin = contents.appendingPathComponent("MacOS")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let executable = bin.appendingPathComponent("Main")
        try Data([0]).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        try plist(["CFBundleIdentifier": identifier, "CFBundleName": name, "CFBundleExecutable": "Main"])
            .write(to: contents.appendingPathComponent("Info.plist"))
    }

    private static func response(_ id: String, volume: String = "/", location: String, paths: [String]? = nil) throws -> Data {
        var fields: [String: Any] = ["pkgid": id, "volume": volume, "install-location": location]
        if let paths { fields["paths"] = Dictionary(uniqueKeysWithValues: paths.map { ($0, ["mode": 4096]) }) }
        return try plist(fields)
    }

    private static func plist(_ value: Any) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: value, format: .xml, options: 0)
    }
}

private actor InstallerDiscoveryCalls {
    private(set) var calls: [[String]] = []
    func append(_ args: [String]) { calls.append(args) }
}
