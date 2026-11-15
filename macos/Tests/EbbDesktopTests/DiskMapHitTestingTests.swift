import AppKit
import QuartzCore
import XCTest
@testable import EbbDesktop

@MainActor
final class DiskMapHitTestingTests: XCTestCase {
    func testDenseHitQueriesMatchTheOriginalFrontToBackPathSearch() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            view.configure(try DenseDiskMapFixture.configuration(mode: mode)); view.layoutSubtreeIfNeeded()
            let builds = view.geometryBuilds
            let points = (-1...20).flatMap { x in (-1...18).map { y in CGPoint(x: Double(x) * 800 / 19, y: Double(y) * 600 / 17) } }
            for point in points {
                let reference = view.regions.indices.reversed().first { view.regions[$0].shape.contains(point) }
                XCTAssertEqual(view.region(at: point), reference, "\(mode) at \(point)")
            }
            XCTAssertEqual(view.geometryBuilds, builds)
            view.detach()
        }
    }
    func testMeasuredDenseHitQueriesConsumeEveryResultWithoutRebuildingGeometry() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            view.configure(try DenseDiskMapFixture.configuration(mode: mode)); view.layoutSubtreeIfNeeded()
            let builds = view.geometryBuilds
            let points = (0..<323).map { index in CGPoint(x: Double(index % 19) * 800 / 18, y: Double(index / 19) * 600 / 16) }
            for point in points { _ = view.region(at: point) }
            var nanoseconds: [UInt64] = [], checksum = 0
            for index in 0..<2_000 {
                let start = DispatchTime.now().uptimeNanoseconds
                let hit = view.region(at: points[index % points.count])
                nanoseconds.append(DispatchTime.now().uptimeNanoseconds - start)
                checksum &+= (hit ?? -1) + 1
            }
            nanoseconds.sort()
            let result: [String: Any] = ["mode": mode.rawValue, "regions": view.regions.count, "queries": nanoseconds.count, "medianMicroseconds": Double(nanoseconds[1_000]) / 1_000, "p95Microseconds": Double(nanoseconds[1_900]) / 1_000, "maxMicroseconds": Double(nanoseconds.last!) / 1_000, "checksum": checksum, "geometryBuilds": view.geometryBuilds - builds, "livePointerOrFrameBenchmark": false]
            print("DISK_MAP_HIT_MEASUREMENT " + String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), as: UTF8.self))
            XCTAssertEqual(view.geometryBuilds, builds); XCTAssertGreaterThan(checksum, 0)
            view.detach()
        }
    }
    func testMorphHitTestingUsesPresentedPathsAndLateCompletionCannotRetireANewerMorph() throws {
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        let configuration = try DenseDiskMapFixture.configuration(mode: .sunburst, reduceMotion: false)
        view.configure(configuration); view.layoutSubtreeIfNeeded()
        XCTAssertNil(view.pathMorph)
        let folder = try XCTUnwrap(configuration.root.children?.last)
        view.configure(.init(root: folder, base: "/SampleDisk/Workspace-11", mode: .sunburst, unique: false, age: false, now: 0, canGoUp: true, reduceMotion: false)); view.layoutSubtreeIfNeeded()
        let first = try XCTUnwrap(view.pathMorph)
        for point in [CGPoint(x: 450, y: 310), CGPoint(x: 650, y: 310), CGPoint(x: 400, y: 300)] {
            let reference = view.regions.indices.reversed().first { (view.regionLayers[$0].presentation()?.path ?? view.regions[$0].shape).contains(point) }
            XCTAssertEqual(view.region(at: point), reference)
        }
        view.configure(configuration); view.layoutSubtreeIfNeeded()
        let second = try XCTUnwrap(view.pathMorph)
        XCTAssertNotEqual(first, second)
        view.completePathMorph(first); XCTAssertEqual(view.pathMorph, second)
        view.completePathMorph(second); XCTAssertNil(view.pathMorph)
        view.configure(.init(root: folder, base: "/SampleDisk/Workspace-11", mode: .sunburst, unique: false, age: false, now: 0, canGoUp: true, reduceMotion: false)); view.layoutSubtreeIfNeeded()
        XCTAssertNotNil(view.pathMorph)
        view.configure(.init(root: folder, base: "/SampleDisk/Workspace-11", mode: .sunburst, unique: false, age: true, now: 0, canGoUp: true, reduceMotion: true)); view.layoutSubtreeIfNeeded()
        XCTAssertNil(view.pathMorph)
        XCTAssertNil(view.region(at: .init(x: CGFloat.nan, y: 10)))
        view.detach(); XCTAssertNil(view.pathMorph); XCTAssertNil(view.region(at: .zero))
    }
}
