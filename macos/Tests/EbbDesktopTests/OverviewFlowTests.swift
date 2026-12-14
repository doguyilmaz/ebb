import AppKit
import XCTest
@testable import EbbDesktop

@MainActor
final class OverviewFlowTests: XCTestCase {
    func testStreamWidthsAndEndpointsMatchTheFiveLargestRows() throws {
        var config = try DenseDiskMapFixture.configuration(mode: .sunburst)
        config.overviewFlow = true
        let view = OverviewMapNSView()
        defer { view.detach() }
        for size in [CGSize(width: 600, height: 340), CGSize(width: 638, height: 380), CGSize(width: 1010, height: 680)] {
            view.setFrameSize(size)
            view.configure(config, enabled: true)
            view.layoutSubtreeIfNeeded()
            let streams = OverviewFlow.streams(config, size: view.map.bounds.size)
            XCTAssertEqual(streams.map { $0.part.node.name }, (7...11).reversed().map { "Workspace-\($0)" })
            XCTAssertEqual(view.map.regions.count, 5)
            XCTAssertTrue(view.map.centerReadout.isHidden)
            let width = streams.reduce(0.0) { $0 + $1.span }
            for (index, stream) in streams.enumerated() {
                let row = view.rows[index]
                XCTAssertEqual(stream.part.path, row.part.path)
                XCTAssertEqual(stream.span / width, CGFloat(12 - index) / 50, accuracy: 0.0001)
                XCTAssertTrue(view.map.bounds.contains(stream.frame))
                let tip = CGPoint(x: stream.frame.maxX - 1, y: row.frame.midY)
                let foot = CGPoint(x: stream.frame.minX + stream.span / 2, y: stream.frame.maxY - 1)
                for point in [tip, foot] {
                    XCTAssertEqual(view.map.region(at: point), index)
                    XCTAssertEqual(view.map.regions.filter { $0.contains(point) }.count, 1)
                }
            }
        }
    }

    func testLinkedFocusAndSwitchBackToFullMap() throws {
        var config = try DiskMapRefinementFixture.configuration()
        config.overviewFlow = true
        let view = OverviewMapNSView(frame: CGRect(x: 0, y: 0, width: 638, height: 380))
        defer { view.detach() }
        view.configure(config, enabled: true)
        view.layoutSubtreeIfNeeded()
        let builds = view.map.geometryBuilds
        let row = try XCTUnwrap(view.rows.first)
        XCTAssertEqual(row.part.node.name, "Work")
        for _ in 0..<100 {
            row.beginHover()
            XCTAssertEqual(view.map.hovered, 0)
            row.endHover()
        }
        XCTAssertEqual(view.map.geometryBuilds, builds)
        XCTAssertTrue(view.map.regionLayers.allSatisfy { $0.streamDetail != nil })
        var listed: [String] = []
        view.map.showContents = { listed.append($0) }
        view.rows.filter { $0.part.node.isMapSummary }.forEach { $0.performClick(nil) }
        XCTAssertEqual(listed, ["/SampleDisk", "/SampleDisk"])
        view.map.highlight(0, animated: false, controlsCursor: false)
        XCTAssertTrue(row.linkedHighlight)
        config.overviewFlow = false
        view.configure(config, enabled: true)
        view.layoutSubtreeIfNeeded()
        XCTAssertTrue(view.map.regions.contains { $0.part.depth == 2 })
        XCTAssertTrue(view.map.regionLayers.allSatisfy { $0.streamDetail == nil })
        XCTAssertFalse(view.map.centerReadout.isHidden)
        XCTAssertNil(view.map.hovered)
    }
}
