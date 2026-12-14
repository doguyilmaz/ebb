import AppKit
import XCTest
@testable import EbbDesktop

@MainActor
final class DiskMapLensTests: XCTestCase {
    func testLensMovesToActiveShapeWithoutRebuildingMap() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            defer { view.detach() }
            view.configure(try DenseDiskMapFixture.configuration(mode: mode))
            view.layoutSubtreeIfNeeded()
            let builds = view.geometryBuilds
            XCTAssertLessThanOrEqual(view.lens.facetCount, 10)
            let regions = view.regions.indices.filter {
                let bounds = view.regions[$0].shapeBounds
                return bounds.width > 10 && bounds.height > 10
            }
            XCTAssertGreaterThan(regions.count, 1)
            let workspace = NSWorkspace.shared
            for index in regions.prefix(2) {
                view.highlight(index, animated: false, controlsCursor: false)
                if mode == .sunburst || workspace.accessibilityDisplayShouldReduceTransparency || workspace.accessibilityDisplayShouldIncreaseContrast {
                    XCTAssertNil(view.lens.attachedLayer)
                    XCTAssertEqual(view.lens.facetCount, 0)
                } else {
                    XCTAssertTrue(view.lens.attachedLayer === view.regionLayers[index])
                }
            }
            view.highlight(nil, controlsCursor: false)
            XCTAssertNil(view.lens.attachedLayer)
            XCTAssertEqual(builds, view.geometryBuilds)
        }
    }

    func testReliefProtectsTextAndRetiresWhenSwitchingToAge() throws {
        for mode in [ExplorerMode.treemap, .icicle] {
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 845, height: 602))
            defer { view.detach() }
            view.configure(try DiskMapRefinementFixture.configuration(mode: mode))
            view.layoutSubtreeIfNeeded()
            let layers = view.lens.facets
            let workspace = NSWorkspace.shared
            if !workspace.accessibilityDisplayShouldReduceTransparency && !workspace.accessibilityDisplayShouldIncreaseContrast {
                XCTAssertFalse(layers.isEmpty)
            }
            for relief in layers {
                let mask = try XCTUnwrap((relief.mask as? CAShapeLayer)?.path)
                XCTAssertTrue(relief.superlayer === view.layer)
                for tile in view.regionLayers {
                    for text in [tile.nameText, tile.sizeText].compactMap({ $0 }) where !text.isHidden {
                        let point = CGPoint(x: text.frame.midX - relief.frame.minX, y: text.frame.midY - relief.frame.minY)
                        XCTAssertFalse(mask.contains(point))
                    }
                }
            }
            let builds = view.geometryBuilds
            for index in view.regions.indices { view.highlight(index, animated: false, controlsCursor: false) }
            XCTAssertEqual(view.lens.facets, layers)
            view.configure(try DiskMapRefinementFixture.configuration(mode: mode, age: true))
            view.layoutSubtreeIfNeeded()
            XCTAssertTrue(view.lens.facets.isEmpty)
            XCTAssertTrue(layers.allSatisfy { $0.superlayer == nil })
            XCTAssertEqual(view.geometryBuilds, builds)
        }
    }

    func testThinColumnGroupsOpenTheirParentWithoutCoveringFileTargets() throws {
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        defer { view.detach() }
        view.configure(try DenseDiskMapFixture.configuration(mode: .icicle))
        view.layoutSubtreeIfNeeded()
        var opened: [String] = []
        view.open = { opened.append($0) }
        var grouped = 0
        for (index, region) in view.regions.enumerated() {
            for gap in region.columnGaps {
                grouped += 1
                let point = CGPoint(x: gap.midX, y: gap.midY)
                let hit = try XCTUnwrap(view.region(at: point))
                XCTAssertEqual(hit, index)
                view.perform(.init(generation: view.generation, item: view.regions[hit].part.hoverItem), keyboard: false)
                XCTAssertEqual(opened.last, region.part.path)
            }
            if !region.isBranch {
                XCTAssertEqual(view.region(at: CGPoint(x: region.shapeBounds.midX, y: region.shapeBounds.midY)), index)
            }
        }
        XCTAssertGreaterThan(grouped, 0)
        XCTAssertEqual(opened.count, grouped)
    }
}
