import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ExpandedBreadcrumbLayoutTests: XCTestCase {
    func testExpandedPathRemainsOnOneLineWhileOpeningAnotherFolder() throws {
        let suite = "ebb.expanded-breadcrumb." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.treemap.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let paths = [
            "/SampleDisk/.npm/_cacache/content-v2/sha512",
            "/SampleDisk/Creative projects/Client 東京/Archive/2026/Print/Final",
            "/SampleDisk/Very long project archive with international client deliverables/Original photographs and production source material/Final"
        ]
        for (index, path) in paths.enumerated() {
            for width in [888.0, 1068.0] {
                for dark in [false, true] {
                    let store = try OverviewFixture.store()
                    store.path = path; store.slice = try OverviewFixture.map(at: path); store.expandedChart = .explorer
                    let (host, window) = AppLibraryFixture.mount(
                        ExpandedChartPane(store: store, chart: .explorer).defaultAppStorage(defaults)
                            .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, dark ? .dark : .light),
                        size: CGSize(width: width, height: 640))
                    defer { window.contentView = nil }
                    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                    var previousNavigationPixels: Data?
                    var previousRestorePixels: Data?
                    var previousMapFrame: CGRect?
                    for pending in [false, true] {
                        store.pendingFolderPath = pending ? "/SampleDisk/Downloads" : nil
                        host.layoutSubtreeIfNeeded()
                        let last = index == 0 ? "sha512" : "Final"
                        var labels = ["Up", "SampleDisk", last, "Rings", "Blocks", "Columns", "Restore layout"]
                        if index == 1 { labels += ["2026", "Print"] }
                        if pending { labels.append("Opening Downloads") }
                        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                        host.cacheDisplay(in: host.bounds, to: bitmap)
                        // Compare painted controls rather than approximate OCR boxes, which vary
                        // when the new feedback joins Restore layout in the recognized text line.
                        let navigationPixels = try RenderedViewPixels.bytes(in: bitmap, pointSize: host.bounds.size,
                            topRect: CGRect(x: 0, y: 50, width: width, height: 50))
                        let restorePixels = try RenderedViewPixels.bytes(in: bitmap, pointSize: host.bounds.size,
                            topRect: CGRect(x: width - 160, y: 10, width: 150, height: 40))
                        if let previousNavigationPixels { XCTAssertEqual(navigationPixels, previousNavigationPixels) }
                        if let previousRestorePixels { XCTAssertEqual(restorePixels, previousRestorePixels) }
                        // Keep failed-case renders: OCR must not hide an actual multiline label.
                        if let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] {
                            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to:
                                URL(fileURLWithPath: directory).appendingPathComponent("expanded-path-\(index)-\(Int(width))-\(dark ? "dark" : "light")-\(pending ? "opening" : "idle").png"))
                        }
                        var words = try RenderedViewText.frames(in: host, labels: labels)
                        let trail = CGRect(x: 0, y: 50, width: width, height: 50)
                        // Compare the breadcrumb and mode in the same crop. Full-window OCR can
                        // shift the last component's box when the map is directly below it.
                        let row = try RenderedViewText.frames(in: host, labels: ["Up", "SampleDisk", last, "Rings"], region: trail)
                        words.merge(row) { _, local in local }
                        for label in labels {
                            XCTAssertNotNil(words[label], "path=\(index), width=\(width), dark=\(dark), pending=\(pending): \(label)")
                        }
                        if let root = words["SampleDisk"], let leaf = words[last], let mode = words["Rings"] {
                            XCTAssertLessThan(root.height, 20)
                            XCTAssertLessThan(leaf.height, 20)
                            XCTAssertEqual(root.midY, leaf.midY, accuracy: 3)
                            XCTAssertEqual(root.midY, mode.midY, accuracy: 3)
                            XCTAssertLessThan(root.maxX, leaf.minX)
                            XCTAssertLessThan(leaf.maxX, mode.minX)
                        }
                        let map = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
                        XCTAssertEqual(map.configuration?.base, path)
                        let mapFrame = map.convert(map.bounds, to: host)
                        XCTAssertTrue(host.bounds.contains(mapFrame))
                        if let previousMapFrame { XCTAssertEqual(mapFrame, previousMapFrame, "Opening feedback must not move the chart") }
                        previousNavigationPixels = navigationPixels; previousRestorePixels = restorePixels
                        previousMapFrame = mapFrame
                    }
                }
            }
        }
    }
}
