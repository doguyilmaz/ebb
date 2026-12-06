import Foundation
import XCTest
@testable import EbbRuntime

final class BackgroundApplicationReferenceTests: XCTestCase {
    func testArgumentsWithDistinctPathSpellingsKeepTheirOwnReferences() {
        let first = "/Apps/Café.app", second = "/Apps/Cafe\u{301}.app"
        let refs = BackgroundApplicationResolver.references(
            ["ProgramArguments": [first, second, second + "/helper", first + "/other"]], program: first)
        XCTAssertEqual(refs.count, 3)
        XCTAssertEqual(Set(refs).count, 3)
        let item = BackgroundItem(path: "/owned/helper.plist", label: "org.example.helper", executable: first,
                                  scope: .userAgents, status: .targetFound, applicationReferences: refs)
        XCTAssertTrue(item.referencesMultipleApps)
        let snapshot = BackgroundInventorySnapshot(items: [item], unreadableSources: [], limited: false, checkedAt: Date())
        XCTAssertEqual(snapshot.references(to: second).first?.references, [.argument(applicationPath: second)])
        let single = BackgroundItem(path: item.path, label: item.label, executable: first, scope: .userAgents,
                                    status: .targetFound, applicationReferences: [.program(applicationPath: first), .argument(applicationPath: first)])
        XCTAssertFalse(single.referencesMultipleApps)
    }

    func testUnresolvedDeclarationsSurviveWithoutInventingAnApplicationPath() {
        let identifiers = ["org.example.missing", "org.example.missing", "org.example.present"]
        let references = BackgroundApplicationResolver.references(["AssociatedBundleIdentifiers": identifiers], program: nil,
            lookup: { BackgroundApplicationResolver.association($0, paths: $0 == "org.example.present" ? ["/Applications/Present.app"] : []) })
        XCTAssertEqual(references, [
            .association(identifier: "org.example.missing", resolvedPath: nil),
            .association(identifier: "org.example.present", resolvedPath: "/Applications/Present.app"),
        ])
        XCTAssertNil(references.first?.applicationPath)
        XCTAssertEqual(references.first?.declaredIdentifier, "org.example.missing")
        XCTAssertTrue(references[0].explanation.contains("did not resolve"))
        let invalid = BackgroundApplicationResolver.references(["AssociatedBundleIdentifiers": "org.example.missing"], program: nil,
            lookup: { BackgroundApplicationResolver.association($0, paths: ["/Applications/Present.app/../Different.app"]) })
        XCTAssertEqual(invalid, [.association(identifier: "org.example.missing", resolvedPath: nil)])
    }

    func testAllReferencesKeepTheirOriginWithoutRetainingArgumentsOrChangingInvocation() throws {
        let app = "/Applications/Studio.app", other = "/Applications/Viewer.app"
        let program = app + "/Contents/MacOS/helper"
        let references = BackgroundApplicationResolver.references([
            "ProgramArguments": [program, other + "/Contents/tool", "secret-token", other + "/Contents/tool"],
            "AssociatedBundleIdentifiers": ["org.example.studio", "org.example.studio"]
        ], program: program, lookup: { BackgroundApplicationResolver.association($0, paths: [app]) })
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
        ], program: "/Applications/Program.app/tool", lookup: { id in
            lookups += 1
            return BackgroundApplicationResolver.association(id, paths: ["/Applications/\(id).app"])
        })
        XCTAssertEqual(lookups, 16)
        XCTAssertEqual(references.count, 33)
        XCTAssertFalse(references.contains { $0.applicationPath?.contains("Argument16") == true })
        XCTAssertTrue(BackgroundApplicationResolver.references(["AssociatedBundleIdentifiers": ["bad\nid", "", String(repeating: "x", count: 256)]], program: nil,
            lookup: { id in
                XCTFail("Invalid identifier reached lookup")
                return .association(identifier: id, resolvedPath: nil)
            }).isEmpty)
    }

    func testAmbiguousAssociationRetainsBoundedExactPathsWithoutSelectingAnApp() {
        let identifier = "org.example.studio"
        let composed = "/Applications/Café.app"
        let decomposed = "/Applications/Cafe\u{301}.app"
        let limited = [composed, decomposed] + (0..<6).map { "/Volumes/Archive \($0)/Studio.app" }
        let reference = BackgroundApplicationResolver.association(identifier,
            paths: [composed, composed, "/Applications/Studio.app/child", decomposed] +
                (0..<20).map { "/Volumes/Archive \($0)/Studio.app" })
        XCTAssertEqual(reference, .ambiguousAssociation(identifier: identifier, candidatePaths: limited, hasMore: true))
        XCTAssertNil(reference.applicationPath)
        XCTAssertEqual(reference.applicationPaths.map { Data($0.utf8) }, limited.map { Data($0.utf8) })
        let item = BackgroundItem(path: "/owned/studio-helper.plist", label: "org.example.render-worker", executable: "/bin/sh",
            scope: .userAgents, status: .targetFound, applicationReferences: [reference])
        XCTAssertTrue(item.hasAmbiguousAppAssociation)
        XCTAssertFalse(item.referencesMultipleApps, "Several possible copies are a single identifier declaration")
        XCTAssertNil(item.applicationPath)
        XCTAssertEqual(item.title, item.label)
        let direct = BackgroundItem(path: "/owned/direct-helper.plist", label: "org.example.studio-helper",
            executable: composed + "/Contents/MacOS/Worker", scope: .userAgents, status: .targetFound)
        let snapshot = BackgroundInventorySnapshot(items: [item, direct], unreadableSources: [], limited: false, checkedAt: .now)
        XCTAssertEqual(snapshot.references(to: composed).map(\.item), [item, direct])
        XCTAssertEqual(snapshot.references(to: decomposed).map(\.item), [item])
        XCTAssertEqual(snapshot.references(to: "/Earlier/Studio.app", historicalIdentifier: identifier).map(\.item), [item])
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
