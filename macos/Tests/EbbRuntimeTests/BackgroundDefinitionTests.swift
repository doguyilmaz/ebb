import Darwin
import Foundation
import XCTest
@testable import EbbRuntime

final class BackgroundDefinitionTests: XCTestCase {
    func testLinkedConfigurationBindsItsAliasTargetAndNeverRetainsPrivateValues() throws {
        let root = try BackgroundControlFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let item = try BackgroundControlFixture.write(root)
        let target = root.appendingPathComponent("formula.plist"), source = URL(fileURLWithPath: item.path)
        try FileManager.default.moveItem(at: source, to: target); try FileManager.default.createSymbolicLink(at: source, withDestinationURL: target)
        let definition = try BackgroundDefinition.read(item, home: root, uid: getuid())
        XCTAssertEqual(definition.resolved, target.path)
        XCTAssertFalse(String(describing: definition).contains("private-argument-fixture"))
        XCTAssertFalse(String(describing: definition).contains("private-environment-fixture"))
        try FileManager.default.removeItem(at: source)
        let second = root.appendingPathComponent("another.plist"); try FileManager.default.copyItem(at: target, to: second)
        try FileManager.default.createSymbolicLink(at: source, withDestinationURL: second)
        XCTAssertNotEqual(try BackgroundDefinition.read(item, home: root, uid: getuid()), definition)
    }
    func testWritablePlistsAndSpecialFilesCannotBecomeControlAuthority() throws {
        let root = try BackgroundControlFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let item = try BackgroundControlFixture.write(root), path = URL(fileURLWithPath: item.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o666], ofItemAtPath: item.path)
        XCTAssertThrowsError(try BackgroundDefinition.read(item, home: root, uid: getuid()))
        try FileManager.default.removeItem(at: path); XCTAssertEqual(mkfifo(item.path, 0o600), 0)
        XCTAssertThrowsError(try BackgroundDefinition.read(item, home: root, uid: getuid()))
        try FileManager.default.removeItem(at: path)
        try Data(repeating: 65, count: 1_048_577).write(to: path)
        XCTAssertThrowsError(try BackgroundDefinition.read(item, home: root, uid: getuid()))
    }
}
