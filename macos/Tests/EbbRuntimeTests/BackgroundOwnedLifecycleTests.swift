import Darwin
import Foundation
import XCTest
@testable import EbbRuntime

final class BackgroundOwnedLifecycleTests: XCTestCase {
    func testOwnedChildProcessPausesAndResumesOnlyItsFixtureRegistration() async throws {
        let root = try BackgroundControlFixture.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let item = try BackgroundControlFixture.write(root), source = try Data(contentsOf: URL(fileURLWithPath: item.path))
        let sentinel = root.appendingPathComponent("keep.txt"), executable = root.appendingPathComponent("fake launchctl")
        let disabled = root.appendingPathComponent("disabled"), loaded = root.appendingPathComponent("loaded")
        try Data("Unrelated owned bytes".utf8).write(to: sentinel)
        try Data().write(to: loaded)
        let registration: [String: Any] = ["Label": item.label, "ProgramArguments": [item.executable!, "private-argument-fixture"]]
        try PropertyListSerialization.data(fromPropertyList: registration, format: .xml, options: 0).write(to: root.appendingPathComponent("registration.plist"))
        let quote: (String) -> String = { "'" + $0.replacingOccurrences(of: "'", with: "'\"'\"'") + "'" }
        let domain = "gui/" + String(getuid()), target = domain + "/" + item.label
        let script = """
        #!/bin/sh
        set -eu
        [ "$HOME" = \(quote(root.path)) ]
        [ "$PATH" = /usr/bin:/bin:/usr/sbin:/sbin ]
        [ "${PRIVATE_TOKEN+x}" != x ]
        cd \(quote(root.path))
        case "$1" in
          manageruid) [ "$#" = 1 ]; echo \(getuid()) ;;
          managername) [ "$#" = 1 ]; echo Aqua ;;
          print-disabled)
            [ "$#" = 2 ] && [ "$2" = \(quote(domain)) ]
            if [ -f disabled ]; then value=true; else value=false; fi
            echo 'disabled services = {'
            echo '  "\(item.label)" => '"$value"
            echo '}' ;;
          list)
            [ "$#" = 2 ] && [ "$2" = \(quote(item.label)) ]
            [ -f loaded ] || exit 113
            /bin/cat registration.plist ;;
          disable) [ "$#" = 2 ] && [ "$2" = \(quote(target)) ]; : > disabled ;;
          enable) [ "$#" = 2 ] && [ "$2" = \(quote(target)) ]; /bin/rm disabled ;;
          bootout) [ "$#" = 2 ] && [ "$2" = \(quote(target)) ]; /bin/rm loaded ;;
          bootstrap) [ "$#" = 3 ] && [ "$2" = \(quote(domain)) ] && [ "$3" = \(quote(item.path)) ]; : > loaded ;;
          *) exit 91 ;;
        esac
        """
        try script.write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let service = BackgroundControlService(home: root, uid: getuid(), executable: executable.path, execute: { try await OwnedProcessRunner.run(executable: $0, arguments: $1, environment: $2, timeout: $3) })
        let pause = try await service.prepare(.pause, for: item)
        XCTAssertFalse(FileManager.default.fileExists(atPath: disabled.path), "Preparing a review never mutates the fixture")
        let paused = try await service.perform(pause)
        XCTAssertFalse(paused.loaded); XCTAssertFalse(paused.startupAllowed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: loaded.path))
        let resume = try await service.prepare(.resume, for: item)
        let resumed = try await service.perform(resume)
        XCTAssertTrue(resumed.loaded); XCTAssertTrue(resumed.startupAllowed)
        XCTAssertTrue(FileManager.default.fileExists(atPath: loaded.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: disabled.path))
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: item.path)), source)
        XCTAssertEqual(try Data(contentsOf: sentinel), Data("Unrelated owned bytes".utf8))
    }
}
