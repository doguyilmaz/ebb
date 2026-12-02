import AppKit
import EbbCore
import QuartzCore
import XCTest
@testable import EbbDesktop

@MainActor
final class DiskMapHitTestingTests: XCTestCase {
    func testRingLabelsUseTheAvailableSectorAndStayInsideItsEdges() throws {
        let json = #"{"id":1,"name":"Project Archive","kind":0,"alloc":100,"unique":100,"files":1,"children":[{"id":2,"name":"Campaign Export.mov","kind":1,"alloc":100,"unique":100,"files":1}]}"#
        let root = try JSONDecoder().decode(DiskNode.self, from: Data(json.utf8))
        let single = DiskMapConfiguration(root: root, base: "/Studio/Project Archive", mode: .sunburst, unique: false,
                                          age: false, now: 0, canGoUp: true, reduceMotion: true)
        let size = CGSize(width: 680, height: 480)
        let only = try XCTUnwrap(DiskMapGeometry.regions(single, size: size).first)
        let font = NSFont.systemFont(ofSize: 13, weight: .medium)
        let fullNameWidth = ("Campaign Export.mov" as NSString).size(withAttributes: [.font: font]).width
        XCTAssertGreaterThan(only.labelRect.width, fullNameWidth)
        let dense = try DenseDiskMapFixture.configuration(mode: .sunburst)
        for configuration in [single, dense] {
            for dimensions in [size, CGSize(width: 540, height: 430), CGSize(width: 1250, height: 1040)] {
                let regions = DiskMapGeometry.regions(configuration, size: dimensions)
                for region in regions where !region.labelRect.isEmpty {
                    let rect = region.labelRect
                    let transform = CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: region.rotation)
                    for x in [-rect.width / 2, rect.width / 2] {
                        for y in [-rect.height / 2, rect.height / 2] {
                            XCTAssertTrue(region.contains(CGPoint(x: x, y: y).applying(transform)), region.part.path)
                        }
                    }
                }
            }
        }
    }

    func testDenseColumnsUseTheWholeMapAndRestoreDepthWhenFilesFit() throws {
        let root = try columnRoot(groups: (1...12).map { ("Workspace-\($0)", 19, 1_048_576) })
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        defer { view.detach() }
        view.configure(columnConfiguration(root)); view.layoutSubtreeIfNeeded()

        XCTAssertEqual(view.regions.count, 12)
        XCTAssertTrue(view.regions.allSatisfy { $0.shapeBounds.maxX == 798.5 && !$0.isBranch })
        let first = try XCTUnwrap(view.regions.first)
        let folder = try XCTUnwrap(view.region(at: CGPoint(x: 780, y: first.shapeBounds.midY)))
        var opened: String?
        view.open = { opened = $0 }
        view.perform(.init(generation: view.generation, item: view.regions[folder].part.hoverItem), keyboard: false)
        XCTAssertEqual(opened, "/DenseMap/Workspace-1")

        view.setFrameSize(CGSize(width: 800, height: 1200))
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(view.regions.count, 240)
        let parent = try XCTUnwrap(view.regions.first)
        XCTAssertTrue(parent.isBranch)
        XCTAssertLessThan(parent.shapeBounds.width, view.bounds.width * 0.3)
        let parentHit = try XCTUnwrap(view.region(at: CGPoint(x: parent.shapeBounds.midX, y: parent.shapeBounds.midY)))
        opened = nil
        view.perform(.init(generation: view.generation, item: view.regions[parentHit].part.hoverItem), keyboard: false)
        XCTAssertEqual(opened, "/DenseMap/Workspace-1")
        let leaf = try XCTUnwrap(view.regions.first { $0.part.path == "/DenseMap/Workspace-1/Project-1.bin" })
        XCTAssertGreaterThan(leaf.shapeBounds.width, view.bounds.width * 0.7)
        XCTAssertEqual(leaf.shapeBounds.minY, parent.shapeBounds.minY, accuracy: 0.001)
        XCTAssertEqual(leaf.shapeBounds.height, view.bounds.height / 228 - 3, accuracy: 0.001)
        let file = try XCTUnwrap(view.region(at: CGPoint(x: leaf.shapeBounds.midX, y: leaf.shapeBounds.midY)))
        var inspected: String?
        view.inspect = { inspected = $0 }
        view.perform(.init(generation: view.generation, item: view.regions[file].part.hoverItem), keyboard: false)
        XCTAssertEqual(inspected, leaf.part.path)
    }

    func testColumnsFillShortBranchesWhilePreservingNeighborsWithVisibleChildren() throws {
        let root = try columnRoot(groups: [("Dense", 100, 1), ("Readable", 2, 50)])
        let configuration = columnConfiguration(root)
        let regions = DiskMapGeometry.regions(configuration, size: CGSize(width: 800, height: 600))
        XCTAssertEqual(regions.map(\.part.path), ["/DenseMap/Dense", "/DenseMap/Readable",
            "/DenseMap/Readable/Project-1.bin", "/DenseMap/Readable/Project-2.bin"])
        let dense = try XCTUnwrap(regions.first)
        XCTAssertFalse(dense.isBranch)
        XCTAssertTrue(dense.contains(CGPoint(x: 780, y: 150)))
        let readable = try XCTUnwrap(regions.first { $0.part.path == "/DenseMap/Readable" })
        XCTAssertTrue(readable.isBranch)
        XCTAssertLessThan(readable.shapeBounds.width, 240)
        let last = try XCTUnwrap(regions.last)
        XCTAssertTrue(last.contains(CGPoint(x: 780, y: 525)))
        XCTAssertEqual(last.shapeBounds.height, 147, accuracy: 0.001)
        XCTAssertFalse(dense.contains(CGPoint(x: 780, y: 525)))
    }

    func testBlocksShowsTheFolderSizeWhenItsChildrenHaveNoDrawableWeight() throws {
        let json = #"{"id":1,"name":"Projects","kind":0,"alloc":2000000,"unique":1000000,"files":1,"children":[{"id":2,"name":"Design","kind":0,"alloc":2000000,"unique":1000000,"files":1,"children":[{"id":3,"name":"Shared.pdf","kind":1,"alloc":1000000,"unique":0,"files":1}]}]}"#
        let root = try JSONDecoder().decode(DiskNode.self, from: Data(json.utf8))
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        defer { view.detach() }
        for unique in [false, true] {
            view.configure(.init(root: root, base: "/Projects", mode: .treemap, unique: unique, age: false, now: 0,
                                 canGoUp: false, reduceMotion: true))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(view.regions.count, unique ? 1 : 2)
            let folder = try XCTUnwrap(view.regions.first)
            XCTAssertEqual(folder.part.path, "/Projects/Design")
            XCTAssertEqual(folder.isBranch, !unique)
            XCTAssertEqual(folder.showsSize, unique)
            if unique {
                XCTAssertEqual(view.regionLayers[0].sizeText?.string as? String, DiskFormat.bytes(1_000_000))
                let center = CGPoint(x: folder.shapeBounds.midX, y: folder.shapeBounds.midY)
                let hit = try XCTUnwrap(view.region(at: center))
                var opened: String?
                view.open = { opened = $0 }
                view.perform(.init(generation: view.generation, item: view.regions[hit].part.hoverItem), keyboard: false)
                XCTAssertEqual(opened, "/Projects/Design")
            }
        }
    }

    private func columnConfiguration(_ root: DiskNode) -> DiskMapConfiguration {
        .init(root: root, base: "/DenseMap", mode: .icicle, unique: false, age: false, now: 0, canGoUp: false, reduceMotion: true)
    }

    private func columnRoot(groups: [(String, Int, UInt64)]) throws -> DiskNode {
        let children = groups.enumerated().map { index, group -> [String: Any] in
            let (name, count, bytes) = group
            let leaves = (1...count).map { file in
                ["id": (index + 1) * 1_000 + file, "name": "Project-\(file).bin", "kind": 1,
                 "alloc": bytes, "unique": bytes, "files": 1] as [String: Any]
            }
            return ["id": index + 1, "name": name, "kind": 0, "alloc": UInt64(count) * bytes,
                    "unique": UInt64(count) * bytes, "files": count, "children": leaves]
        }
        let total = groups.reduce(0) { $0 + UInt64($1.1) * $1.2 }
        let data = try JSONSerialization.data(withJSONObject: ["id": 0, "name": "DenseMap", "kind": 0,
            "alloc": total, "unique": total, "files": groups.reduce(0) { $0 + $1.1 }, "children": children])
        return try JSONDecoder().decode(DiskNode.self, from: data)
    }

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
            defer { view.detach() }
            view.configure(try DenseDiskMapFixture.configuration(mode: mode))
            for size in [CGSize(width: 800, height: 600), CGSize(width: 570, height: 430)] {
                view.setFrameSize(size)
                view.layoutSubtreeIfNeeded()
                let builds = view.geometryBuilds
                for x in -1...20 {
                    for y in -1...33 {
                        let point = CGPoint(x: CGFloat(x) * size.width / 19, y: CGFloat(y) * size.height / 32)
                        let reference = view.regions.indices.reversed().first { view.regions[$0].shape.contains(point) }
                        XCTAssertEqual(view.region(at: point), reference, "\(mode) at \(point) in \(size)")
                    }
                }
                XCTAssertEqual(view.geometryBuilds, builds)
            }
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
