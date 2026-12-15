import Foundation
import XCTest
@testable import EbbRuntime

final class LocalModelInventoryTests: XCTestCase {
    func testSelectedLayersAreCountedOnceAndUnverifiedStoresHaveNoTotals() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? manager.removeItem(at: root) }
        let directory = root.appendingPathComponent("manifests/registry.test/library/sample")
        let blobs = root.appendingPathComponent("blobs")
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        try manager.createDirectory(at: blobs, withIntermediateDirectories: true)
        func layer(_ key: String, _ size: Int) throws -> [String: Any] {
            let hash = String(repeating: key, count: 64)
            try Data(repeating: 1, count: size).write(to: blobs.appendingPathComponent("sha256-" + hash))
            return ["digest": "sha256:" + hash, "size": size]
        }
        let config = try layer("a", 4), shared = try layer("b", 80)
        for (name, own) in [("one", try layer("c", 10)), ("two", try layer("d", 20))] {
            let manifest: [String: Any] = ["schemaVersion": 2, "config": config, "layers": [shared, own, shared]]
            try JSONSerialization.data(withJSONObject: manifest).write(to: directory.appendingPathComponent(name))
        }
        let inventory = try LocalModelInventory.read(at: root.path)
        XCTAssertEqual(inventory.models.map(\.bytes), [104, 94])
        let first = inventory.usage(for: [inventory.models[0].id])
        XCTAssertEqual(first.exclusive, 20)
        XCTAssertEqual(first.shared, 84)
        let all = inventory.usage(for: Set(inventory.models.map(\.id)))
        XCTAssertEqual(all.exclusive, 114)
        XCTAssertEqual(all.shared, 0)
        let extra = directory.appendingPathComponent("extra")
        try manager.createSymbolicLink(at: extra, withDestinationURL: directory.appendingPathComponent("one"))
        XCTAssertThrowsError(try LocalModelInventory.read(at: root.path))
        try manager.removeItem(at: extra)
        try Data("{}".utf8).write(to: extra)
        XCTAssertThrowsError(try LocalModelInventory.read(at: root.path))
        try manager.removeItem(at: extra)
        _ = try layer("a", 6)
        XCTAssertThrowsError(try LocalModelInventory.read(at: root.path))
        try manager.removeItem(at: blobs)
        XCTAssertThrowsError(try LocalModelInventory.read(at: root.path))
    }
}
