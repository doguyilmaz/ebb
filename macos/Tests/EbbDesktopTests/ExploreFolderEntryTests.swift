import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

final class ExploreFolderEntryTests: XCTestCase {
    func testSizeNameAndFileOrdersPreserveChartIdentityAndOriginalPalette() throws {
        let root = try DiskMapRefinementFixture.configuration().root
        let sizes = ExploreFolderEntry.listing(root: root, base: "/SampleDisk", query: "", unique: false, order: .largest)
        XCTAssertEqual(sizes.map(\.node.name), ["Work", "Shared.dat", "other", "2 small files", "Empty"])
        XCTAssertEqual(sizes.map(\.paletteIndex), [2, 1, 4, 3, 0])
        let unique = ExploreFolderEntry.listing(root: root, base: "/SampleDisk", query: "", unique: true, order: .largest)
        XCTAssertEqual(unique.map(\.node.name), ["Work", "other", "2 small files", "Empty", "Shared.dat"])
        let names = ExploreFolderEntry.listing(root: root, base: "/SampleDisk", query: "", unique: false, order: .name)
        XCTAssertEqual(names.map(\.node.name), ["2 small files", "Empty", "other", "Shared.dat", "Work"])
        let files = ExploreFolderEntry.listing(root: root, base: "/SampleDisk", query: "", unique: false, order: .files)
        XCTAssertEqual(files.map(\.node.name), ["2 small files", "other", "Shared.dat", "Work", "Empty"])
        for list in [unique, names, files] {
            XCTAssertEqual(Set(list.map(\.id)), Set(sizes.map(\.id)))
            for entry in list { XCTAssertEqual(entry.paletteIndex, sizes.first { $0.id == entry.id }?.paletteIndex) }
        }
        let filtered = ExploreFolderEntry.listing(root: root, base: "/SampleDisk", query: "WORK", unique: false, order: .name)
        XCTAssertEqual(filtered.map(\.path), ["/SampleDisk/Work"]); XCTAssertEqual(filtered.first?.paletteIndex, 2)
    }

    func testIdentityDisambiguatesRepeatedNodeIDsAndPreservesLiteralNames() throws {
        let root = try JSONDecoder().decode(DiskNode.self, from: Data(#"{"id":0,"name":"root","kind":0,"alloc":10,"unique":10,"files":2,"children":[{"id":0,"name":"Budget #1 %.pdf","kind":1,"alloc":5,"unique":5,"files":1},{"id":0,"name":"small files","kind":4,"alloc":5,"unique":5,"files":1}]}"#.utf8))
        let entries = ExploreFolderEntry.listing(root: root, base: "/", query: "", unique: false, order: .largest)
        XCTAssertEqual(entries.map(\.path), ["/Budget #1 %.pdf", "/small files"])
        XCTAssertEqual(Set(entries.map(\.id)).count, 2)
        XCTAssertTrue(entries[1].node.isMapSummary)
    }

    @MainActor
    func testContentsProjectionKeepsCountsColorsAndLatestProtectionWhenReusingAnOrder() throws {
        func root(rule: String) throws -> DiskNode {
            try JSONDecoder().decode(DiskNode.self, from: Data("""
                {"id":0,"name":"root","kind":0,"alloc":10,"unique":10,"files":2,"children":[
                  {"id":1,"name":"Budget 20.pdf","kind":1,"alloc":5,"unique":0,"files":1,"ruleProtection":"\(rule)"},
                  {"id":2,"name":"Budget 2.pdf","kind":1,"alloc":5,"unique":5,"files":1}
                ]}
                """.utf8))
        }
        let state = ExploreState()
        let sort = ContentsSort(order: .name, unique: false)
        XCTAssertEqual(sort, ContentsSort(order: .name, unique: true))
        XCTAssertNotEqual(ContentsSort(order: .largest, unique: true), ContentsSort(order: .largest, unique: false))
        let first = try root(rule: "Office copy")
        let all = state.contentsRows(root: first, at: "/Studio", sort: sort, filter: "budget")
        XCTAssertEqual(all.total, 2)
        XCTAssertEqual(all.matchedAllocation, 10)
        XCTAssertEqual(all.matchedUnique, 5)
        XCTAssertEqual(all.visible.map(\.path), ["/Studio/Budget 2.pdf", "/Studio/Budget 20.pdf"])
        XCTAssertEqual(all.visible.map(\.paletteIndex), [1, 0])
        let narrowed = state.contentsRows(root: first, at: "/Studio", sort: sort, filter: "20")
        XCTAssertEqual(narrowed.total, 2)
        XCTAssertEqual(narrowed.matchedAllocation, 5)
        XCTAssertEqual(narrowed.matchedUnique, 0)
        XCTAssertEqual(narrowed.visible.map(\.path), ["/Studio/Budget 20.pdf"])
        XCTAssertEqual(narrowed.visible.first?.node.ruleProtection, "Office copy")
        let noMatches = state.contentsRows(root: first, at: "/Studio", sort: sort, filter: "Design brief")
        XCTAssertEqual(noMatches.total, 2)
        XCTAssertTrue(noMatches.visible.isEmpty)
        let replaced = state.contentsRows(root: try root(rule: "Client archive"), at: "/Studio", sort: sort, filter: "20")
        XCTAssertEqual(replaced.visible.first?.node.ruleProtection, "Client archive")
        XCTAssertEqual(replaced.visible.first?.id, narrowed.visible.first?.id)
    }

    @MainActor
    func testContentsProjectionMatchesUncachedResultsAtTheMapLimit() throws {
        let entries = (0..<250).map { index -> [String: Any] in
            ["id": index + 1, "name": "Delivery \((index * 47) % 250) — studio archive", "kind": 1,
             "alloc": index + 100, "unique": index + 100, "files": 1]
        }
        let raw: [String: Any] = ["id": 0, "name": "Studio", "kind": 0, "alloc": 56125, "unique": 56125,
                                  "files": 250, "children": entries]
        let root = try JSONDecoder().decode(DiskNode.self, from: JSONSerialization.data(withJSONObject: raw))
        let state = ExploreState()
        let path = "/Studio"
        let sort = ContentsSort(order: .name, unique: false)
        let filters = ["", "delivery 2", "Archive", "download"]
        func uncached(_ query: String) -> [ExploreFolderEntry] {
            ExploreFolderEntry.listing(root: root, base: path, query: query, unique: sort.unique, order: sort.order)
        }
        func cached(_ query: String) -> [ExploreFolderEntry] {
            state.contentsRows(root: root, at: path, sort: sort, filter: query).visible
        }
        for query in filters {
            let expected = uncached(query)
            let projected = cached(query)
            XCTAssertEqual(projected.map(\.path), expected.map(\.path))
            XCTAssertEqual(projected.map(\.paletteIndex), expected.map(\.paletteIndex))
        }
        guard ProcessInfo.processInfo.environment["EBB_QA_MEASURE_CONTENTS"] == "1" else { return }
        func time(_ read: (String) -> [ExploreFolderEntry], queries: [String]) -> Double {
            let start = ProcessInfo.processInfo.systemUptime
            var count = 0
            for readIndex in 0..<100 { count += read(queries[readIndex % queries.count]).count }
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            XCTAssertGreaterThan(count, 0)
            return elapsed * 10_000
        }
        for (name, queries) in [("steady", [""]), ("filters", filters)] {
            let baseline = (0..<5).map { _ in time(uncached, queries: queries) }.sorted()
            let projection = (0..<5).map { _ in time(cached, queries: queries) }.sorted()
            print("Contents 250 entries \(name): \(baseline[2]) → \(projection[2]) µs per read")
        }
    }
}
