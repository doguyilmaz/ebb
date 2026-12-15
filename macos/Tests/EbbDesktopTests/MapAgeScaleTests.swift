import AppKit
import XCTest
@testable import EbbDesktop

@MainActor
final class MapAgeScaleTests: XCTestCase {
    func testAgeBucketsMatchScanCutoffsAndUseOpaqueColors() throws {
        let now: Int64 = 1_800_000_000
        let cuts = [7, 30, 91, 365, 730]
        for dark in [false, true] {
            func color(_ stamp: Int64?) -> NSColor {
                EbbTheme.resolved(EbbTheme.nativeAgeColor(modified: stamp, now: Double(now)), dark: dark)
            }
            var previous = color(now)
            XCTAssertEqual(previous, color(now + 20))
            XCTAssertEqual(color(nil), color(0))
            XCTAssertEqual(color(nil).alphaComponent, 1)
            for day in cuts {
                let boundary = now - Int64(day * 86_400)
                XCTAssertEqual(color(boundary + 1), previous)
                let next = color(boundary)
                XCTAssertEqual(next.alphaComponent, 1)
                XCTAssertNotEqual(next, color(nil))
                if dark { XCTAssertGreaterThan(next.greenComponent, previous.greenComponent) }
                else { XCTAssertLessThan(next.greenComponent, previous.greenComponent) }
                previous = next
            }
            XCTAssertEqual(previous.blueComponent, CGFloat(dark ? 205 : 138) / 255, accuracy: 0.001)
        }
    }

    func testAgeIsIndependentOfFolderDepthAndReflections() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            defer { view.detach() }
            view.configure(try DiskMapRefinementFixture.configuration(mode: mode))
            view.layoutSubtreeIfNeeded()
            let builds = view.geometryBuilds
            view.configure(try DiskMapRefinementFixture.configuration(mode: mode, age: true))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(view.geometryBuilds, builds)
            let folder = try XCTUnwrap(view.regions.firstIndex { $0.part.node.name == "Work" })
            let file = try XCTUnwrap(view.regions.firstIndex { $0.part.node.name == "report.bin" })
            XCTAssertEqual(view.regionLayers[folder].fillColor, view.regionLayers[file].fillColor)
            view.highlight(file, animated: false, controlsCursor: false)
            XCTAssertNil(view.lens.attachedLayer)
            XCTAssertEqual(view.lens.facetCount, 0)
        }
    }
}
