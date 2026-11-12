import AppKit
import EbbCore
import XCTest
@testable import EbbDesktop

final class ChartAccuracyTests: XCTestCase {
    func testAllocatedAndUniqueWeightsConserveACompleteSliceIncludingVirtualRemainders() throws {
        let json = #"{"id":0,"name":"scan","kind":0,"alloc":100,"unique":70,"files":5,"children":[{"id":1,"name":"Actual folder","kind":0,"alloc":60,"unique":40,"files":2,"children":[{"id":4,"name":"one","kind":1,"alloc":30,"unique":10,"files":1},{"id":5,"name":"two","kind":1,"alloc":30,"unique":30,"files":1}]},{"id":2,"name":"other","kind":1,"alloc":20,"unique":0,"files":1},{"id":3,"name":"other","kind":3,"alloc":20,"unique":30,"files":2}]}"#
        let root = try JSONDecoder().decode(DiskNode.self, from: Data(json.utf8))
        for unique in [false, true] {
            let parts = SunburstLayout.parts(root: root, base: "/scan", unique: unique)
            let top = parts.filter { $0.depth == 1 }
            XCTAssertEqual(top.reduce(0) { $0 + $1.end - $1.start }, 2 * .pi, accuracy: 0.000001)
            let parent = try XCTUnwrap(top.first { $0.path == "/scan/Actual folder" })
            let children = parts.filter { $0.depth == 2 }
            XCTAssertEqual(children.reduce(0) { $0 + $1.end - $1.start }, parent.end - parent.start, accuracy: 0.000001)
            let wantedShare = unique ? 40.0 / 70 : 0.6
            XCTAssertEqual((parent.end - parent.start) / (2 * .pi), wantedShare, accuracy: 0.000001)
            for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
                let config = DiskMapConfiguration(root: root, base: "/scan", mode: mode, unique: unique, age: false, now: 0, canGoUp: false, reduceMotion: true)
                let regions = DiskMapGeometry.regions(config, size: CGSize(width: 800, height: 600))
                XCTAssertTrue(regions.allSatisfy { !$0.shape.boundingBoxOfPath.isNull && $0.shape.boundingBoxOfPath.width > 0 && $0.shape.boundingBoxOfPath.height > 0 })
                XCTAssertEqual(regions.filter { $0.part.depth == 1 }.count, top.count)
            }
        }
    }
}
