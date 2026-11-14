import AppKit
import EbbCore
import Foundation
@testable import EbbDesktop

@MainActor
enum SourcesFixture {
    static func inventory(count: Int = 32, long: Bool = false, empty: Bool = false, cachedLargest: Bool = false) throws -> PackageInventory {
        let packages: [[String: Any]] = empty ? [] : (0..<count).map { index in
            ["name": index == 0 ? (long ? "@studio/" + String(repeating: "workspace-東京-", count: 10) : "@studio/image-engine") : "package-\(index)",
             "bytes": 512_000_000 - index * 1000, "copies": index == 0 ? 32 : 3,
             "versions": index == 0 ? (0..<24).map { "2.4.\($0)" } : ["1.0.0"],
             "projects": (0..<(index == 0 ? 20 : 3)).map { project in
                "/SampleDisk/Projects/" + (long ? String(repeating: "Müşteri arşivi 東京 — ", count: 8) + "Project-\(project)" : "Project-\(project)")
             }]
        }
        let cache: [[String: Any]] = empty ? [] : [["name": "@studio/image-engine", "bytes": cachedLargest ? 900_000_000 : 98_000_000, "versions": ["2.4.0", "2.4.1"]], ["name": "typescript", "bytes": 72_000_000, "versions": ["5.7.0"]]]
        return try JSONDecoder().decode(PackageInventory.self, from: JSONSerialization.data(withJSONObject: ["projects": empty ? 0 : 24, "nodeModules": empty ? 0 : 6_300_000_000, "cacheBytes": empty ? 0 : 170_000_000, "packages": packages, "cache": cache]))
    }
    static func graph() throws -> SourceGraph {
        let data = #"{"total":10000000000,"nodes":[{"id":"p:Projects","label":"Projects","column":0,"bytes":7000000000,"path":"/SampleDisk/Projects"},{"id":"p:Library","label":"Library","column":0,"bytes":3000000000,"path":"/SampleDisk/Library"},{"id":"o:Development","label":"Development","column":1,"bytes":7000000000},{"id":"o:Apps","label":"Apps","column":1,"bytes":3000000000},{"id":"k:code","label":"code","column":2,"bytes":7000000000},{"id":"k:cache","label":"cache","column":2,"bytes":3000000000}],"links":[{"from":"p:Projects","to":"o:Development","bytes":7000000000},{"from":"p:Library","to":"o:Apps","bytes":3000000000},{"from":"o:Development","to":"k:code","bytes":7000000000},{"from":"o:Apps","to":"k:cache","bytes":3000000000}]}"#
        return try JSONDecoder().decode(SourceGraph.self, from: Data(data.utf8))
    }
    static func views(_ root: NSView) -> [NSView] { [root] + root.subviews.flatMap { views($0) } }
}
