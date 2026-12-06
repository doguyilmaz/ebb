import AppKit
import XCTest
@testable import EbbDesktop

@MainActor
final class OverviewMapInteractionTests: XCTestCase {
    func testRankedRowsKeepPaletteIdentityAndRouteFilesAndSummariesSafely() throws {
        let view = try makeView()
        defer { view.detach() }
        XCTAssertEqual(view.rows.map { $0.part.node.name }, ["Work", "Shared.dat", "other", "2 small files"])
        XCTAssertEqual(view.rows.map { $0.part.colorIndex }, [2, 1, 4, 3], "Ranking must not change the map's original palette slots")
        var opened: [String] = [], inspected: [String] = [], listed: [String] = []
        view.map.open = { opened.append($0) }; view.map.inspect = { inspected.append($0) }; view.map.showContents = { listed.append($0) }
        for row in view.rows { row.performClick(nil) }
        XCTAssertEqual(opened, ["/SampleDisk/Work"])
        XCTAssertEqual(inspected, ["/SampleDisk/Shared.dat"])
        XCTAssertEqual(listed, ["/SampleDisk", "/SampleDisk"], "Aggregates must never authorize synthetic paths")
        XCTAssertTrue(view.rows.allSatisfy { $0.accessibilityLabel()?.contains(DiskFormat.bytes($0.part.node.alloc)) == true })
        for row in view.rows {
            XCTAssertEqual(row.share, (row.part.end - row.part.start) / (2 * .pi), accuracy: 0.0001)
            XCTAssertTrue(row.accessibilityLabel()?.contains("of the map") == true)
        }
    }

    func testKeyboardFocusLinksARowAndTransfersToMapWhenHeightShrinks() throws {
        let view = try makeView()
        let window = NSWindow(contentRect: view.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        defer { view.detach(); window.contentView = nil }
        let row = try XCTUnwrap(view.rows.first)
        XCTAssertTrue(window.makeFirstResponder(row))
        XCTAssertEqual(view.hoverState.current?.item.path, row.part.path)
        XCTAssertTrue(row.linkedHighlight)
        view.setFrameSize(NSSize(width: 638, height: 240))
        view.layoutSubtreeIfNeeded()
        XCTAssertTrue(row.isHidden)
        XCTAssertTrue(window.firstResponder === view.map)
        XCTAssertNil(view.hoverState.current)
    }

    func testBidirectionalHoverDoesNotRebuildGeometryAndRetiresOldRows() throws {
        let view = try makeView()
        defer { view.detach() }
        let row = try XCTUnwrap(view.rows.first)
        row.beginHover()
        XCTAssertEqual(view.map.hovered.map { view.map.regions[$0].part.path }, "/SampleDisk/Work")
        let builds = view.map.geometryBuilds, publications = view.hoverState.publications
        for _ in 0..<1000 { row.beginHover() }
        XCTAssertEqual(view.map.geometryBuilds, builds)
        XCTAssertEqual(view.hoverState.publications, publications)
        row.endHover()
        let childIndex = try XCTUnwrap(view.map.regions.firstIndex { $0.part.path == "/SampleDisk/Work/report.bin" })
        view.map.highlight(childIndex, animated: false, controlsCursor: false)
        XCTAssertTrue(row.linkedHighlight, "A chart descendant should identify its top-level folder")
        XCTAssertFalse(view.rows[1].linkedHighlight)
        view.configure(try configuration(workID: 99), enabled: true); view.layoutSubtreeIfNeeded()
        XCTAssertTrue(row.isDetached)
        row.beginHover(); row.performClick(nil)
        XCTAssertNil(view.hoverState.current)
        XCTAssertEqual(view.hoverState.retainedReceiverCount(), view.rows.count + 1)
        view.detach()
        XCTAssertEqual(view.hoverState.retainedReceiverCount(), 0)
    }

    func testDisabledOrDetachedSurfaceDoesNotActivateAndReleasesCallbacks() throws {
        weak var weakView: OverviewMapNSView?
        var retainedRow: OverviewMapItemButton?
        var opened = 0
        try autoreleasepool {
            let view = try makeView(); weakView = view
            let row = try XCTUnwrap(view.rows.first); retainedRow = row
            view.map.open = { _ in opened += 1 }
            view.configure(try configuration(), enabled: false)
            row.beginHover(); row.performClick(nil)
            XCTAssertEqual(opened, 0); XCTAssertNil(view.hoverState.current)
            XCTAssertEqual(view.hoverState.retainedReceiverCount(), 0)
            view.configure(try configuration(), enabled: true)
            row.performClick(nil); XCTAssertEqual(opened, 1)
            view.detach()
        }
        XCTAssertNil(weakView)
        retainedRow?.performClick(nil); XCTAssertEqual(opened, 1)
    }

    func testTransientNarrowLayoutRetiresHiddenRowHoverWithoutLosingMapAccess() throws {
        let view = try makeView(); defer { view.detach() }
        let row = try XCTUnwrap(view.rows.first)
        row.beginHover(); XCTAssertNotNil(view.hoverState.current)
        view.setFrameSize(NSSize(width: 500, height: 380)); view.layoutSubtreeIfNeeded()
        XCTAssertNil(view.hoverState.current)
        XCTAssertEqual(view.map.frame, view.bounds)
        XCTAssertTrue(row.isHidden)
        row.beginHover(); XCTAssertNil(view.hoverState.current)
        view.setFrameSize(NSSize(width: 638, height: 380)); view.layoutSubtreeIfNeeded()
        XCTAssertFalse(row.isHidden)
        row.beginHover(); XCTAssertNotNil(view.hoverState.current)
    }

    func testDenseLandingHoverWorkIsBoundedWithoutGeometryRebuilds() throws {
        let view = OverviewMapNSView(frame: NSRect(x: 0, y: 0, width: 638, height: 380))
        view.configure(try DenseDiskMapFixture.configuration(mode: .sunburst), enabled: true)
        view.layoutSubtreeIfNeeded(); defer { view.detach() }
        XCTAssertEqual(view.rows.count, 5)
        let builds = view.map.geometryBuilds
        var samples: [UInt64] = [], checksum = 0
        for index in 0..<1000 {
            let row = view.rows[index % view.rows.count]
            let start = DispatchTime.now().uptimeNanoseconds
            row.beginHover()
            checksum += (view.map.hovered ?? -1) + 1
            row.endHover()
            samples.append(DispatchTime.now().uptimeNanoseconds - start)
        }
        samples.sort()
        XCTAssertGreaterThan(checksum, 0); XCTAssertEqual(view.map.geometryBuilds, builds)
        print("OVERVIEW_LINKED_HOVER " + String(decoding: try JSONSerialization.data(withJSONObject: ["transitions": samples.count, "regions": view.map.regions.count, "medianMicroseconds": Double(samples[500]) / 1000, "p95Microseconds": Double(samples[950]) / 1000, "geometryBuilds": view.map.geometryBuilds - builds, "liveInputOrFPS": false], options: [.sortedKeys]), as: UTF8.self))
    }

    private func makeView() throws -> OverviewMapNSView {
        let view = OverviewMapNSView(frame: NSRect(x: 0, y: 0, width: 638, height: 380))
        view.configure(try configuration(), enabled: true); view.layoutSubtreeIfNeeded()
        return view
    }
    private func configuration(workID: Int = 2) throws -> DiskMapConfiguration {
        let slice = try DiskMapHoverTestFixture.slice(workID: workID)
        return DiskMapConfiguration(root: try XCTUnwrap(slice.root), base: slice.path, mode: .sunburst, unique: false, age: false, now: 0, canGoUp: false, reduceMotion: true)
    }
}
