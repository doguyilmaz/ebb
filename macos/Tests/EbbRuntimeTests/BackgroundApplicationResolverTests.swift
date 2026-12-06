import XCTest
@testable import EbbRuntime

final class BackgroundApplicationResolverTests: XCTestCase {
    func testWrapperAndDeclaredAssociationDoNotPresentAHelperAsAnApp() {
        let app = "/Applications/Example Studio.app", arguments = ["/bin/sh", app + "/Contents/Helpers/run.sh", "private-argument"]
        let references = BackgroundApplicationResolver.references(["ProgramArguments": arguments, "AssociatedBundleIdentifiers": ["org.example.Studio"]],
            program: "/bin/sh", lookup: { BackgroundApplicationResolver.association($0, paths: [app]) })
        XCTAssertEqual(references, [.argument(applicationPath: app), .association(identifier: "org.example.Studio", resolvedPath: app)])
        let item = BackgroundItem(path: "/owned/agent.plist", label: "org.example.helper", executable: "/bin/sh", scope: .userAgents, status: .targetFound, applicationReferences: references)
        XCTAssertNil(item.applicationPath)
        XCTAssertEqual(item.title, "org.example.helper")
        XCTAssertEqual(item.executable, "/bin/sh")
    }
    func testAssociationLookupDoesNotUseUnboundedArgumentsOrInvalidIdentifiers() {
        let values = Array(repeating: "--private", count: 16) + ["/Applications/Should Not Be Guessed.app/script"]
        XCTAssertTrue(BackgroundApplicationResolver.references(["ProgramArguments": values], program: "/bin/sh").isEmpty)
        XCTAssertTrue(BackgroundApplicationResolver.references(["AssociatedBundleIdentifiers": [String(repeating: "a", count: 256), "bad\u{0}id"]], program: nil, lookup: { id in
            XCTFail("Invalid identifier reached native lookup")
            return .association(identifier: id, resolvedPath: nil)
        }).isEmpty)
        XCTAssertNil(BackgroundApplicationResolver.applicationPath(in: "relative.app/helper"))
    }
}
