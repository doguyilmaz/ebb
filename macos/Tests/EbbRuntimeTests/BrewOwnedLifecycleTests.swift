import XCTest
@testable import EbbRuntime

final class BrewOwnedLifecycleTests: XCTestCase {
    func testRealOwnedProcessPinsUnpinsAndRemovesOnlyItsFixtureKeg() async throws {
        let root = try BrewCaskFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let keg = root.appendingPathComponent("keg"), sentinel = root.appendingPathComponent("keep.txt"), executable = root.appendingPathComponent("brew")
        try FileManager.default.createDirectory(at: keg, withIntermediateDirectories: true)
        try Data("Owned neighboring bytes".utf8).write(to: sentinel)
        try BrewTestInventory.data().write(to: root.appendingPathComponent("normal.json"))
        try BrewTestInventory.data(pinned: true).write(to: root.appendingPathComponent("pinned.json"))
        try Data(#"{"formulae":[],"casks":[]}"#.utf8).write(to: root.appendingPathComponent("empty.json"))
        let quotedRoot = "'" + root.path.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
        let script = """
        #!/bin/sh
        set -eu
        cd \(quotedRoot)
        case "$*" in
          'info --json=v2 --installed'|'info --json=v2 --formula studio/tools/sample')
            if [ ! -d keg ]; then /bin/cat empty.json
            elif [ -f pinned ]; then /bin/cat pinned.json
            else /bin/cat normal.json; fi ;;
          'pin --formula studio/tools/sample') : > pinned ;;
          'unpin --formula studio/tools/sample') /bin/rm pinned ;;
          'uses --installed --recursive studio/tools/sample') : ;;
          'uninstall --formula --dry-run studio/tools/sample') echo 'Would uninstall sample 1.0.0' ;;
          'uninstall --formula studio/tools/sample') /bin/rmdir keg ;;
          *) exit 91 ;;
        esac
        """
        try script.write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let service = BrewService(executable: executable.path, home: root.path, execute: { try await OwnedProcessRunner.run(executable: $0, arguments: $1, environment: $2, timeout: $3) }, identify: BrewInstallationIdentity.read)
        let initial = try await service.inventory(), original = try XCTUnwrap(initial.packages.first { $0.kind == .formula })
        let pin = try await service.prepare(.pin, for: original)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("pinned").path))
        let pinned = try await service.perform(pin), pinnedPackage = try XCTUnwrap(pinned.packages.first { $0.id == original.id })
        XCTAssertTrue(pinnedPackage.pinned == true)
        let unpin = try await service.prepare(.unpin, for: pinnedPackage), unpinned = try await service.perform(unpin)
        let package = try XCTUnwrap(unpinned.packages.first { $0.id == original.id })
        XCTAssertTrue(package.pinned == false)
        let removal = try await service.prepare(.remove, for: package)
        XCTAssertTrue(FileManager.default.fileExists(atPath: keg.path), "Dry-run does not remove the fixture")
        let result = try await service.perform(removal); XCTAssertTrue(result.packages.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: keg.path))
        XCTAssertEqual(try Data(contentsOf: sentinel), Data("Owned neighboring bytes".utf8))
    }
}
