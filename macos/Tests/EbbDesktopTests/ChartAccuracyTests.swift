import AppKit
import EbbCore
import XCTest
@testable import EbbDesktop

final class ChartAccuracyTests: XCTestCase {
    func testColumnsKeepVisibleRegionsInTheirOriginalLanes() throws {
        let dense = try DenseDiskMapFixture.configuration(mode: .icicle)
        let mixed = try DiskMapRefinementFixture.configuration(mode: .icicle)
        for fixture in [dense, mixed] {
            for unique in [false, true] {
                let config = DiskMapConfiguration(root: fixture.root, base: fixture.base, mode: .icicle,
                                                  unique: unique, age: false, now: 0, canGoUp: true, reduceMotion: true)
                let full = SunburstLayout.parts(root: config.root, base: config.base, unique: unique, includesFolderTints: true)
                for height: CGFloat in [48, 104, 312, 599.99, 600, 600.01, 960] {
                    func points(_ angle: Double) -> CGFloat { angle / (2 * .pi) * height }
                    let visible = full.filter { points($0.end - $0.start) > 4 }
                    let regions = DiskMapGeometry.regions(config, size: CGSize(width: 800, height: height))
                    XCTAssertEqual(regions.map(\.part.path), visible.map(\.path))
                    let maxDepth = visible.map(\.depth).max() ?? 0
                    let lane = min(204, 800 / CGFloat(maxDepth + 1))
                    for (index, pair) in zip(regions, visible).enumerated() {
                        let (region, expected) = pair
                        let branch = index + 1 < visible.count && visible[index + 1].depth > expected.depth
                        let x = CGFloat(expected.depth - 1) * lane
                        let rect = CGRect(x: x, y: points(expected.start + .pi / 2),
                                          width: branch ? lane : 800 - x, height: points(expected.end - expected.start))
                        let bounds = region.shapeBounds
                        let inset = rect.insetBy(dx: 1.5, dy: 1.5)
                        XCTAssertEqual(bounds.minX, inset.minX, accuracy: 0.001)
                        XCTAssertEqual(bounds.maxX, region.columnGaps.isEmpty ? inset.maxX : 798.5, accuracy: 0.001)
                        if bounds.height < 2 { XCTAssertTrue(region.labelRect.isNull) }
                        else { XCTAssertEqual(region.labelRect.width, inset.width - 20, accuracy: 0.001) }
                        XCTAssertTrue(region.contains(CGPoint(x: inset.midX, y: inset.midY)))
                        // Short leaves beside a grouped remainder use a narrower gutter between siblings.
                        let parent = regions[..<index].last { $0.part.depth < expected.depth }
                        let compact = !branch && rect.height < 14 && parent?.columnGaps.isEmpty == false
                        let previous = index > 0 ? visible[index - 1] : nil
                        let next = index + 1 < visible.count ? visible[index + 1] : nil
                        let tightTop = compact && previous?.depth == expected.depth && previous?.end == expected.start
                        let tightBottom = compact && next?.depth == expected.depth && next?.start == expected.end
                        XCTAssertEqual(bounds.minY, rect.minY + (tightTop ? 0.4 : 1.5), accuracy: 0.001)
                        XCTAssertEqual(bounds.maxY, rect.maxY - (tightBottom ? 0.4 : 1.5), accuracy: 0.001)
                        for gap in region.columnGaps {
                            XCTAssertTrue(branch)
                            XCTAssertEqual(gap.minX, rect.maxX + 1.5, accuracy: 0.001)
                            XCTAssertEqual(gap.maxX, 798.5, accuracy: 0.001)
                            XCTAssertGreaterThanOrEqual(gap.minY, inset.minY - 0.001)
                            XCTAssertLessThanOrEqual(gap.maxY, inset.maxY + 0.001)
                            XCTAssertTrue(region.contains(CGPoint(x: gap.midX, y: gap.midY)))
                            for child in regions[(index + 1)...].prefix(while: { $0.part.depth > expected.depth }) {
                                XCTAssertFalse(gap.intersects(child.shapeBounds))
                            }
                        }
                        XCTAssertEqual(region.isBranch, branch)
                        XCTAssertEqual(region.part.siblingIndex, expected.siblingIndex)
                        XCTAssertEqual(region.part.colorIndex, expected.colorIndex)
                        XCTAssertEqual(region.part.nestedFolderSlot, expected.nestedFolderSlot)
                    }
                }
            }
        }
    }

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
