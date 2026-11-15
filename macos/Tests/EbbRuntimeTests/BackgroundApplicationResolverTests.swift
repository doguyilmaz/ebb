import XCTest
@testable import EbbRuntime

final class BackgroundApplicationResolverTests: XCTestCase {
    func testWrapperAndDeclaredAssociationImproveNamesWithoutChangingTheProgram() {
        let app = "/Applications/Example Studio.app", arguments = ["/bin/sh", app + "/Contents/Helpers/run.sh", "private-argument"]
        XCTAssertEqual(BackgroundApplicationResolver.resolve(["ProgramArguments": arguments], program: "/bin/sh"), app)
        let resolved = BackgroundApplicationResolver.resolve(["AssociatedBundleIdentifiers": ["org.example.Studio"]], program: "/owned/standalone", lookup: { $0 == "org.example.Studio" ? app : nil })
        XCTAssertEqual(resolved, app)
        let item = BackgroundItem(path: "/owned/agent.plist", label: "org.example.helper", executable: "/bin/sh", scope: .userAgents, status: .targetFound, applicationPath: resolved)
        XCTAssertEqual(item.title, "Example Studio"); XCTAssertEqual(item.executable, "/bin/sh")
    }
    func testAssociationLookupDoesNotUseUnboundedArgumentsOrInvalidIdentifiers() {
        let values = Array(repeating: "--private", count: 16) + ["/Applications/Should Not Be Guessed.app/script"]
        XCTAssertNil(BackgroundApplicationResolver.resolve(["ProgramArguments": values], program: "/bin/sh"))
        XCTAssertNil(BackgroundApplicationResolver.resolve(["AssociatedBundleIdentifiers": [String(repeating: "a", count: 256), "bad\u{0}id"]], program: nil, lookup: { _ in XCTFail("Invalid identifier reached native lookup"); return nil }))
        XCTAssertNil(BackgroundApplicationResolver.applicationPath(in: "relative.app/helper"))
    }
}
