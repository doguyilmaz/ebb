import EbbCore
import Foundation
import XCTest

final class VisualizationResponseTests: XCTestCase {
    func testEmptyVisualizationCollectionsAcceptGoNullArrays() throws {
        let decoder = JSONDecoder()
        let ages = try decoder.decode(AgeDistribution.self, from: Data(#"{"path":"/scan","buckets":null}"#.utf8))
        XCTAssertTrue(ages.buckets.isEmpty)
        let sources = try decoder.decode(SourceGraph.self, from: Data(#"{"nodes":null,"links":null,"total":0}"#.utf8))
        XCTAssertTrue(sources.nodes.isEmpty)
        XCTAssertTrue(sources.links.isEmpty)
        let packages = try decoder.decode(PackageInventory.self, from: Data(#"{"projects":0,"nodeModules":0,"packages":null,"cache":null,"cacheBytes":0}"#.utf8))
        XCTAssertTrue(packages.packages.isEmpty)
        XCTAssertTrue(packages.cache.isEmpty)
        let files = try decoder.decode(FilesResponse.self, from: Data(#"{"path":"/scan","items":null}"#.utf8))
        XCTAssertTrue(files.items.isEmpty)
    }

    func testRecursiveSlicePreservesAllocatedUniqueAndVirtualNodes() throws {
        let json = #"{"path":"/scan","root":{"id":0,"name":"scan","kind":0,"alloc":100,"unique":80,"files":3,"children":[{"id":1,"name":"Documents","kind":0,"alloc":70,"unique":60,"files":2},{"id":4294967295,"name":"other","kind":3,"alloc":30,"unique":20,"files":1,"other":5}]}}"#
        let slice = try JSONDecoder().decode(DiskSlice.self, from: Data(json.utf8))
        XCTAssertEqual(slice.root?.alloc, 100)
        XCTAssertEqual(slice.root?.unique, 80)
        XCTAssertEqual(slice.root?.children?.last?.kind, 3)
        XCTAssertEqual(slice.root?.children?.last?.other, 5)
        XCTAssertNil(slice.root?.children?.first?.children)
    }
}
