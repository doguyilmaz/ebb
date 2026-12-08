import Darwin
import Foundation
import XCTest
@testable import EbbRuntime

final class BackgroundInventoryTests: XCTestCase {
    private func home() throws -> URL {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-background-test-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: home.appendingPathComponent("Library/LaunchAgents"), withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: home) }
        return home
    }

    private func inventory(_ home: URL) -> BackgroundInventory {
        BackgroundInventory(environment: ["EBB_SANDBOX": "1", "EBB_HOME": home.path, "EBB_PORT": "47439"])
    }

    private func write(_ plist: [String: Any], name: String, home: URL) throws -> URL {
        let url = home.appendingPathComponent("Library/LaunchAgents/" + name + ".plist")
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: url)
        return url
    }

    func testConfiguredAndUnavailableTargetsStaySeparateFromUnverifiedNames() async throws {
        let root = try home()
        let executable = root.appendingPathComponent("Example Helper")
        try Data("fixture only, never executed".utf8).write(to: executable)
        _ = try write(["Label": "com.example.present", "ProgramArguments": [executable.path, "private-argument"], "EnvironmentVariables": ["API_KEY": "fixture-secret"]], name: "present", home: root)
        _ = try write(["Label": "com.example.missing", "Program": root.appendingPathComponent("missing").path], name: "missing", home: root)
        _ = try write(["Label": "com.example.relative", "ProgramArguments": ["helper"]], name: "relative", home: root)
        _ = try write(["Label": "com.example.empty", "ProgramArguments": [""]], name: "empty", home: root)
        let result = try await inventory(root).scan()
        XCTAssertEqual(result.items.count, 4)
        XCTAssertTrue(result.items.allSatisfy { $0.scope == .userAgents && $0.path.hasPrefix(root.path) })
        XCTAssertEqual(result.items.first { $0.label == "com.example.present" }?.status, .targetFound)
        XCTAssertEqual(result.items.first { $0.label == "com.example.present" }?.executable, executable.path)
        XCTAssertEqual(result.items.first { $0.label == "com.example.missing" }?.status, .targetUnavailable)
        XCTAssertEqual(result.items.first { $0.label == "com.example.relative" }?.status, .unverified)
        XCTAssertNil(result.items.first { $0.label == "com.example.empty" }?.executable)
        XCTAssertEqual(result.items.filter(\.status.needsReview).count, 1)
        XCTAssertFalse(result.limited)
        XCTAssertTrue(result.unreadableSources.isEmpty)
    }

    func testLinkedHomebrewStylePlistIsReadWithoutLaunchingAnything() async throws {
        let root = try home()
        let target = root.appendingPathComponent("formula.plist")
        try PropertyListSerialization.data(fromPropertyList: ["Label": "homebrew.mxcl.example", "ProgramArguments": ["/usr/bin/true"]], format: .binary, options: 0).write(to: target)
        let link = root.appendingPathComponent("Library/LaunchAgents/homebrew.mxcl.example.plist")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let result = try await inventory(root).scan()
        XCTAssertEqual(result.items.count, 1)
        XCTAssertEqual(result.items.first?.path, link.path)
        XCTAssertEqual(result.items.first?.label, "homebrew.mxcl.example")
        XCTAssertEqual(result.items.first?.status, .targetFound)
    }

    func testMalformedOversizedAndSpecialFilesAreRetainedAsUnreadableEntries() async throws {
        let root = try home()
        let folder = root.appendingPathComponent("Library/LaunchAgents")
        try Data("not a plist".utf8).write(to: folder.appendingPathComponent("broken.plist"))
        try Data(repeating: 0, count: 1_048_577).write(to: folder.appendingPathComponent("oversized.plist"))
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("directory.plist"), withIntermediateDirectories: false)
        XCTAssertEqual(mkfifo(folder.appendingPathComponent("pipe.plist").path, 0o600), 0)
        let result = try await inventory(root).scan()
        XCTAssertEqual(result.items.count, 4)
        XCTAssertTrue(result.items.allSatisfy { $0.status == .unreadable })
    }

    func testDirectoryLimitIsReportedAndDoesNotDescend() throws {
        let root = try home()
        for number in 0..<3 { _ = try write(["Label": "fixture.\(number)"], name: "item\(number)", home: root) }
        let nested = root.appendingPathComponent("Library/LaunchAgents/Nested")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data().write(to: nested.appendingPathComponent("nested.plist"))
        let result = try BackgroundDirectory.entries(at: root.appendingPathComponent("Library/LaunchAgents"), limit: 2, deadline: ProcessInfo.processInfo.systemUptime + 5)
        XCTAssertEqual(result.urls.count, 2)
        XCTAssertTrue(result.limited)
        XCTAssertTrue(result.urls.allSatisfy { $0.deletingLastPathComponent().lastPathComponent == "LaunchAgents" })
    }

    func testInvalidSandboxHomeIsRejectedBeforeInventory() async {
        let inventory = BackgroundInventory(environment: ["EBB_SANDBOX": "1", "EBB_HOME": "/", "EBB_PORT": "47439"])
        do { _ = try await inventory.scan(); XCTFail("Invalid QA home accepted") }
        catch { XCTAssertEqual(error as? EngineLauncherError, .invalidSandboxHome) }
    }

    func testAppNameLeadsEmbeddedHelperTitles() {
        let item = BackgroundItem(path: "/fixture/helper.plist", label: "com.example.background", executable: "/Applications/Example.app/Contents/Helpers/Secondary.app/Contents/MacOS/Helper", scope: .userAgents, status: .unverified)
        XCTAssertEqual(item.title, "Example")
    }
}
