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
}
