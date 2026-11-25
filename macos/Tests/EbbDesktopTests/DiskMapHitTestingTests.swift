import AppKit
import EbbCore
import QuartzCore
import XCTest
@testable import EbbDesktop

@MainActor
final class DiskMapHitTestingTests: XCTestCase {
    func testAccessibilityFramesFollowTheVisibleChartAndMoveWithTheWindow() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let window = NSWindow(contentRect: NSRect(x: 100, y: 200, width: 800, height: 600),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            let view = DiskMapNSView(frame: window.contentLayoutRect)
            window.contentView = view
            defer { window.contentView = nil }
            view.configure(try DenseDiskMapFixture.configuration(mode: mode)); view.layoutSubtreeIfNeeded()
            let elements = try XCTUnwrap(view.accessibilityChildren()).compactMap { $0 as? DiskMapAccessibilityElement }
            XCTAssertEqual(elements.count, view.regions.count)
            func verifyPositions() {
                for (element, region) in zip(elements, view.regions) {
                    let expected = window.convertToScreen(view.convert(region.shape.boundingBoxOfPath, to: nil))
                    let actual = element.accessibilityFrame()
                    XCTAssertEqual(actual.minX, expected.minX, accuracy: 0.5)
                    XCTAssertEqual(actual.minY, expected.minY, accuracy: 0.5, "\(mode) \(region.part.node.mapTitle)")
                    XCTAssertEqual(actual.width, expected.width, accuracy: 0.5)
                    XCTAssertEqual(actual.height, expected.height, accuracy: 0.5)
                }
            }
            verifyPositions()
            window.setFrameOrigin(NSPoint(x: 147, y: 222))
            verifyPositions()
        }
    }

    func testDenseColumnsKeepCompactNamesAndTintTheirFolderSummaries() throws {
        let children = (0..<20).map { index -> [String: Any] in
            ["id": index + 1, "name": "Draft \(index)", "kind": 0, "alloc": 131072, "unique": 131072, "files": 1,
             "children": [["id": 0, "name": "1 small file", "kind": 4, "alloc": 131072, "unique": 131072, "files": 1]]]
        }
        let data = try JSONSerialization.data(withJSONObject: ["id": 0, "name": "Archive", "kind": 0,
            "alloc": 2621440, "unique": 2621440, "files": 20, "children": children])
        let root = try JSONDecoder().decode(DiskNode.self, from: data)
        for mode in [ExplorerMode.icicle, .treemap] {
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 900, height: 540))
            view.configure(.init(root: root, base: "/Archive", mode: mode, unique: false, age: false,
                                 now: 0, canGoUp: false, reduceMotion: true))
            view.layoutSubtreeIfNeeded()
            let summaries = view.regions.indices.filter { view.regions[$0].part.node.isMapSummary }
            let first = try XCTUnwrap(view.regionLayers[try XCTUnwrap(summaries.first)].fillColor)
            let second = try XCTUnwrap(view.regionLayers[try XCTUnwrap(summaries.dropFirst().first)].fillColor)
            XCTAssertNotEqual(first, second, "Different branches keep distinct summary colors")
            if mode == .icicle {
                XCTAssertEqual(summaries.count, 20)
                let parent = try XCTUnwrap(view.regions.firstIndex { $0.part.node.name == "Draft 0" })
                let text = try XCTUnwrap(view.regionLayers[parent].nameText)
                XCTAssertFalse(text.isHidden)
                XCTAssertEqual(text.string as? String, "Draft 0")
                XCTAssertEqual(text.fontSize, 12)
                XCTAssertTrue(view.regions[parent].labelRect.contains(text.frame))
            }
            view.detach()
        }
    }

    func testDenseRingsAllocateOnlyTheTextLayersThatCanBeSeen() throws {
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        view.configure(try DenseDiskMapFixture.configuration(mode: .sunburst)); view.layoutSubtreeIfNeeded()
        defer { view.detach() }
        var visible = 0
        for (region, layer) in zip(view.regions, view.regionLayers) {
            let hasRoom = region.labelRect.width > 60 && region.labelRect.height >= 19
            if hasRoom {
                visible += 1
                let label = try XCTUnwrap(layer.nameText)
                XCTAssertFalse(label.isHidden)
                XCTAssertEqual(label.string as? String, region.part.node.mapTitle)
            } else {
                XCTAssertNil(layer.nameText)
            }
            XCTAssertNil(layer.sizeText)
        }
        XCTAssertGreaterThan(visible, 0)
        XCTAssertLessThan(visible, view.regions.count)
    }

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
