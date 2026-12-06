import AppKit
import Combine
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DiskMapLinkedLayoutTests: XCTestCase {
    func testMountedListAndChartShareHoverWithoutPublishingOrMovingTheWorkspace() throws {
        let suite = "ebb.linked-map." + UUID().uuidString, defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            defaults.set(mode.rawValue, forKey: "explore.mode")
            for unique in [false, true] {
                defaults.set(unique, forKey: "explore.unique")
                for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                    let store = try OverviewFixture.store(); store.section = .explore; store.path = "/SampleDisk"; store.slice = try DiskMapHoverTestFixture.slice()
                    store.selectedPaths = ["/SampleDisk/Work"]
                    let host = NSHostingView(rootView: ExploreView(store: store).frame(width: 1112, height: 704).defaultAppStorage(defaults).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                    host.frame.size = CGSize(width: 1112, height: 704)
                    let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                    window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                    defer { window.contentView = nil }; host.layoutSubtreeIfNeeded()
                    let map = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
                    XCTAssertEqual(map.configuration?.mode, mode); XCTAssertEqual(map.configuration?.unique, unique)
                    let rows = SourcesFixture.views(host).compactMap { $0 as? DiskMapRowHighlightView }
                    let row = try XCTUnwrap(rows.first { $0.representedItem?.path == "/SampleDisk/Work" })
                    XCTAssertGreaterThan(row.bounds.width, 200); XCTAssertGreaterThan(row.bounds.height, 60)
                    let mapFrame = map.convert(map.bounds, to: host), rowFrame = row.convert(row.bounds, to: host), builds = map.geometryBuilds
                    let counters = DiskMapHoverTestCounters()
                    let rootObservation = store.objectWillChange.sink { counters.storeUpdates += 1 }
                    let pageObservation = store.exploreState.objectWillChange.sink { counters.pageUpdates += 1 }
                    let name = "linked-map-\(mode.rawValue)-\(unique ? "unique" : "allocated")-\(appearance)"
                    try render(host, name: name + "-idle")
                    row.beginHover(); host.layoutSubtreeIfNeeded()
                    XCTAssertTrue(row.linkedHighlight); XCTAssertEqual(map.hovered.flatMap { map.regions[$0].part.path }, "/SampleDisk/Work")
                    if mode == .sunburst { XCTAssertEqual(map.centerReadout.title.stringValue, "Work") }
                    try render(host, name: name + "-row")
                    let file = try XCTUnwrap(map.hoverIndices.first { $0.key.path == "/SampleDisk/Work/report.bin" }?.value)
                    map.highlight(file, animated: false, controlsCursor: false); row.endHover(); host.layoutSubtreeIfNeeded()
                    XCTAssertTrue(row.linkedHighlight); XCTAssertEqual(store.exploreState.mapHover.current?.item.path, "/SampleDisk/Work/report.bin")
                    try render(host, name: name + "-chart")
                    map.highlight(nil, animated: false, controlsCursor: false); host.layoutSubtreeIfNeeded()
                    XCTAssertFalse(row.linkedHighlight)
                    XCTAssertEqual(map.convert(map.bounds, to: host), mapFrame); XCTAssertEqual(row.convert(row.bounds, to: host), rowFrame)
                    XCTAssertEqual(map.geometryBuilds, builds); XCTAssertEqual(store.selectedPaths, ["/SampleDisk/Work"])
                    XCTAssertEqual(counters.storeUpdates, 0); XCTAssertEqual(counters.pageUpdates, 0)
                    store.exploreState.folderOrder = .name; host.layoutSubtreeIfNeeded()
                    let sortedRow = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? DiskMapRowHighlightView }.first { $0.representedItem?.path == "/SampleDisk/Work" })
                    sortedRow.beginHover(); host.layoutSubtreeIfNeeded()
                    XCTAssertEqual(map.hovered.flatMap { map.regions[$0].part.path }, "/SampleDisk/Work")
                    XCTAssertEqual(map.geometryBuilds, builds, "Sorting the companion list must not rebuild the map")
                    XCTAssertEqual(map.convert(map.bounds, to: host), mapFrame)
                    XCTAssertEqual(store.selectedPaths, ["/SampleDisk/Work"])
                    sortedRow.endHover()
                    try render(host, name: name + "-clear")
                    withExtendedLifetime((rootObservation, pageObservation)) {}
                }
            }
        }
    }
    private func render(_ view: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_LINKED_MAP_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds)); view.cacheDisplay(in: view.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
