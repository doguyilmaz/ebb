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
}
