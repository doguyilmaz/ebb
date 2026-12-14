import Foundation
import XCTest
@testable import EbbRuntime

final class ModelFileIndexTests: XCTestCase {
    func testRevisionsShareCanonicalBlobsAndRejectEscapingLinks() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let repo = root.appendingPathComponent("hub/models--example--small")
        let blobs = repo.appendingPathComponent("blobs")
        try fm.createDirectory(at: blobs, withIntermediateDirectories: true)
        let hash = String(repeating: "a", count: 64)
        try Data(repeating: 0, count: 80).write(to: blobs.appendingPathComponent(hash))
        for name in ["old", "new"] {
            let path = repo.appendingPathComponent("snapshots/" + name)
            try fm.createDirectory(at: path, withIntermediateDirectories: true)
            try fm.createSymbolicLink(atPath: path.appendingPathComponent("weights").path,
                                      withDestinationPath: "../../blobs/" + hash)
            try Data([1, 2]).write(to: path.appendingPathComponent("config.json"))
        }
        let inventory = try ModelFileIndex.read(at: root.path, hub: true)
        XCTAssertEqual(inventory.models.map(\.bytes), [82, 82])
        let first = try XCTUnwrap(inventory.models.first)
        XCTAssertEqual(inventory.usage(for: [first.id]), .init(exclusive: 2, shared: 80))
        XCTAssertEqual(inventory.usage(for: Set(inventory.models.map(\.id))), .init(exclusive: 84, shared: 0))
        try fm.createSymbolicLink(at: repo.appendingPathComponent("snapshots/old/outside"), withDestinationURL: root)
        XCTAssertThrowsError(try ModelFileIndex.read(at: root.path, hub: true))
    }

    func testStudioCountsHardLinksOnceAndRefusesLinkedFolders() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let a = root.appendingPathComponent("org/a"), b = root.appendingPathComponent("org/b")
        for folder in [a, b] { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }
        let file = a.appendingPathComponent("model.gguf")
        try Data([1, 2, 3]).write(to: file)
        try fm.linkItem(at: file, to: a.appendingPathComponent("copy.gguf"))
        try fm.linkItem(at: file, to: b.appendingPathComponent("copy.gguf"))
        let inventory = try ModelFileIndex.read(at: root.path, hub: false)
        XCTAssertEqual(inventory.models.map(\.bytes), [3, 3])
        XCTAssertEqual(inventory.usage(for: ["org/a"]), .init(exclusive: 0, shared: 3))
        XCTAssertEqual(inventory.usage(for: ["org/a", "org/b"]), .init(exclusive: 3, shared: 0))
        try fm.createSymbolicLink(at: root.appendingPathComponent("other"), withDestinationURL: a)
        XCTAssertThrowsError(try ModelFileIndex.read(at: root.path, hub: false))
    }
}
