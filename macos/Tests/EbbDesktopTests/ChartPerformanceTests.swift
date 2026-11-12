import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

final class ChartPerformanceTests: XCTestCase {
    private func fixture() throws -> DiskNode {
        var next = 0
        func node(_ depth: Int) -> [String: Any] {
            next += 1
            let id = next
            let children: [[String: Any]] = depth < 3 ? (0..<(depth == 0 ? 8 : depth == 1 ? 6 : 4)).map { _ in node(depth + 1) } : []
            let size = children.isEmpty ? 1_000_000 : children.reduce(0) { $0 + ($1["alloc"] as! Int) }
            return ["id": id, "name": "Folder-\(id)", "kind": depth == 3 ? 1 : 0, "alloc": size, "unique": size, "files": 1, "children": children]
        }
        return try JSONDecoder().decode(DiskNode.self, from: JSONSerialization.data(withJSONObject: node(0)))
    }

    func testLayoutsFor250NodeBudget() throws {
        let root = try fixture()
        let parts = SunburstLayout.parts(root: root, base: "/scan", unique: false)
        XCTAssertEqual(parts.count, 248)
        XCTAssertEqual(Set(parts.map(\.id)).count, parts.count)
        let tiles = NestedTreemapLayout.tiles(root: root, base: "/scan", unique: false, bounds: CGRect(x: 0, y: 0, width: 900, height: 600))
        XCTAssertFalse(tiles.isEmpty)
        XCTAssertTrue(tiles.allSatisfy { $0.rect.width > 0 && $0.rect.height > 0 && $0.rect.minX >= 0 && $0.rect.maxX <= 900 && $0.rect.maxY <= 600 })
        measure {
            for _ in 0..<20 {
                _ = SunburstLayout.parts(root: root, base: "/scan", unique: false)
                _ = NestedTreemapLayout.tiles(root: root, base: "/scan", unique: false, bounds: CGRect(x: 0, y: 0, width: 900, height: 600))
            }
        }
    }
}
