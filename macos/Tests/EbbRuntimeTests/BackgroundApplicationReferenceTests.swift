import Foundation
import XCTest
@testable import EbbRuntime

final class BackgroundApplicationReferenceTests: XCTestCase {
    func testUnresolvedDeclarationsSurviveWithoutInventingAnApplicationPath() {
        let identifiers = ["org.example.missing", "org.example.missing", "org.example.present"]
        let references = BackgroundApplicationResolver.references(["AssociatedBundleIdentifiers": identifiers], program: nil,
            lookup: { $0 == "org.example.present" ? "/Applications/Present.app" : nil })
        XCTAssertEqual(references, [
            .association(identifier: "org.example.missing", resolvedPath: nil),
            .association(identifier: "org.example.present", resolvedPath: "/Applications/Present.app"),
        ])
        XCTAssertNil(references.first?.applicationPath)
        XCTAssertEqual(references.first?.declaredIdentifier, "org.example.missing")
        XCTAssertTrue(references[0].explanation.contains("did not resolve"))
        XCTAssertEqual(BackgroundApplicationResolver.resolve(["AssociatedBundleIdentifiers": identifiers], program: nil,
            lookup: { $0 == "org.example.present" ? "/Applications/Present.app" : nil }), "/Applications/Present.app")
        let invalid = BackgroundApplicationResolver.references(["AssociatedBundleIdentifiers": "org.example.missing"], program: nil,
            lookup: { _ in "/Applications/Present.app/../Different.app" })
        XCTAssertEqual(invalid, [.association(identifier: "org.example.missing", resolvedPath: nil)])
    }

    func testAllReferencesKeepTheirOriginWithoutRetainingArgumentsOrChangingInvocation() throws {
        let app = "/Applications/Studio.app", other = "/Applications/Viewer.app"
        let program = app + "/Contents/MacOS/helper"
        let references = BackgroundApplicationResolver.references([
            "ProgramArguments": [program, other + "/Contents/tool", "secret-token", other + "/Contents/tool"],
            "AssociatedBundleIdentifiers": ["org.example.studio", "org.example.studio"]
        ], program: program, lookup: { _ in app })
        XCTAssertEqual(references.count, 3)
        XCTAssertEqual(references.map(\.source), [.program, .argument, .associatedIdentifier])
        XCTAssertEqual(references.map(\.applicationPath), [app, other, app])
        XCTAssertEqual(references.last?.declaredIdentifier, "org.example.studio")
        let item = BackgroundItem(path: "/fixture/unrelated-name.plist", label: "unrelated.helper", executable: program,
            scope: .systemDaemons, status: .targetFound, applicationReferences: references)
        XCTAssertEqual(item.executable, program)
        XCTAssertEqual(item.scope, .systemDaemons)
        XCTAssertEqual(item.applicationPath, app)
        XCTAssertFalse(String(describing: item).contains("secret-token"))
    }

    func testTraversalControlsRelativePathsAndSiblingBundlesDoNotBecomeTheSelectedApp() {
        for path in ["relative/Studio.app/tool", "/Applications/Studio.app/../other", "/Applications/./Studio.app/helper", "/Applications/Studio.app/secret\u{0}", "/Applications/Studio.app/secret\n"] {
            XCTAssertNil(BackgroundApplicationResolver.applicationPath(in: path), path)
        }
        XCTAssertEqual(BackgroundApplicationResolver.applicationPath(in: "/Applications/Studio.app copy.app/tool"), "/Applications/Studio.app copy.app")
        XCTAssertEqual(BackgroundApplicationResolver.applicationPath(in: "/Applications/Studio.app/Contents/Helper.app/tool"), "/Applications/Studio.app")
    }

    func testReferencesStayBoundedAndInvalidIdentifiersNeverReachLookup() {
        var lookups = 0
        let references = BackgroundApplicationResolver.references([
            "ProgramArguments": (0..<100).map { "/Applications/Argument\($0).app/tool" },
            "AssociatedBundleIdentifiers": (0..<100).map { "org.example.app\($0)" }
        ], program: "/Applications/Program.app/tool", lookup: { id in lookups += 1; return "/Applications/\(id).app" })
        XCTAssertEqual(lookups, 16)
        XCTAssertEqual(references.count, 33)
        XCTAssertFalse(references.contains { $0.applicationPath?.contains("Argument16") == true })
        XCTAssertTrue(BackgroundApplicationResolver.references(["AssociatedBundleIdentifiers": ["bad\nid", "", String(repeating: "x", count: 256)]], program: nil,
            lookup: { _ in XCTFail("Invalid identifier reached lookup"); return nil }).isEmpty)
    }

    func testInventoryFindsUnrelatedFilenameWithoutExecutingOrChangingItsDefinition() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-helper-reference-" + UUID().uuidString)
        let directory = root.appendingPathComponent("Library/LaunchAgents")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = root.appendingPathComponent("Applications/Studio.app").path
        let file = directory.appendingPathComponent("unrelated-helper.plist")
        let bytes = try PropertyListSerialization.data(fromPropertyList: ["Label": "vendor.worker", "ProgramArguments": ["/bin/sh", app + "/Contents/run.sh", "fixture-secret"]], format: .xml, options: 0)
        try bytes.write(to: file)
        let inventory = BackgroundInventory(environment: ["EBB_HOME": root.path, "EBB_SANDBOX": "1", "EBB_PORT": "47439"])
        let snapshot = try await inventory.scan()
        let item = try XCTUnwrap(snapshot.items.first)
        XCTAssertEqual(snapshot.items.count, 1)
        XCTAssertEqual(item.applicationReferences, [BackgroundApplicationReference.argument(applicationPath: app)])
        XCTAssertEqual(item.executable, "/bin/sh")
        XCTAssertEqual(item.label, "vendor.worker")
        XCTAssertEqual(try Data(contentsOf: file), bytes)
    }
}
