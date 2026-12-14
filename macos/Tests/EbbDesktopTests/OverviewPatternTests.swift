import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class OverviewPatternTests: XCTestCase {
    private let folders = [
        "Notes", "Fonts", "Fonts in use", "Slides", "Design", "Audio", "References", "Downloads",
        "Exports", "Archive", "Photos", "Projects"
    ]

    func testStorageStyleFitsWithoutScrollingAndLoadsTheRequestedMap() throws {
        let suite = "storage-style-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for style in OverviewStyle.allCases {
            defaults.set(style == .orbit ? nil : style.rawValue, forKey: "storage.mapStyle")
            for dark in [true, false] {
                for small in [true, false] {
                    let store = try OverviewFixture.store(slice: DenseDiskMapFixture.slice(rootName: "Studio Files", folders: folders))
                    let size = small ? CGSize(width: 1200, height: 740) : CGSize(width: 1380, height: 900)
                    let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store)
                        .defaultAppStorage(defaults).environment(\.colorScheme, dark ? .dark : .light),
                        size: size, appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
                    defer { window.contentView = nil }
                    let views = AppLibraryFixture.views(host)
                    let surface = try XCTUnwrap(views.compactMap { $0 as? OverviewMapNSView }.first)
                    XCTAssertEqual(surface.map.configuration?.overviewStyle, style)
                    XCTAssertFalse(surface.map.regions.isEmpty)
                    XCTAssertFalse(AppLibraryFixture.views(surface).contains { $0 is NSScrollView })
                    XCTAssertEqual(surface.map.centerReadout.isHidden, !style.hasCenter)
                    XCTAssertTrue(surface.rows.allSatisfy { !$0.isHidden && !surface.map.frame.intersects($0.frame) })
                    try capture(host, named: "overview-\(style.rawValue)-\(Int(size.width))-\(dark ? "dark" : "light").png")
                }
            }
        }
    }

    func testCompactStoragePreservesTotalsAndRoutesRemainderToRealContents() throws {
        let view = OverviewMapNSView(frame: CGRect(x: 0, y: 0, width: 704, height: 430))
        defer { view.detach() }
        var config = try DenseDiskMapFixture.configuration(mode: .sunburst)
        config.overviewStyle = .mosaic
        let compact = config.overview(expanded: false)
        view.configure(compact, enabled: true)
        view.layoutSubtreeIfNeeded()
        let map = view.map
        XCTAssertEqual(map.regions.count, 6)
        XCTAssertEqual(map.regions.reduce(0) { $0 + $1.part.node.alloc }, config.root.alloc)
        XCTAssertEqual(view.rows.map { $0.part.path }, OverviewFlow.largest(config).map(\.path))
        XCTAssertEqual(view.rows.map { $0.part.colorIndex }, OverviewFlow.largest(config).map(\.colorIndex))
        let group = try XCTUnwrap(map.regions.firstIndex { $0.part.node.isMapSummary })
        let part = map.regions[group].part
        XCTAssertEqual(part.node.alloc, 5_320_000_000)
        XCTAssertEqual(part.node.files, 133)
        var listed: [String] = []
        map.showContents = { listed.append($0) }
        map.inspect = { _ in XCTFail("Grouped items are not files") }
        map.open = { _ in XCTFail("Grouped items are not folders") }
        map.highlight(group, animated: false, controlsCursor: false)
        XCTAssertEqual(map.hovered, group)
        let action = DiskMapAction(generation: map.generation, item: part.hoverItem)
        map.perform(action, keyboard: true)
        XCTAssertEqual(listed, [config.base])
        view.configure(config.overview(expanded: true), enabled: true)
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(map.regions.count, 12)
        XCTAssertNil(map.hovered)
        map.perform(action, keyboard: false)
        XCTAssertEqual(listed.count, 1)
        config.overviewStyle = .orbit
        XCTAssertEqual(config.overview(expanded: false), config)
        for style in [OverviewStyle.orbit, .mosaic] {
            var small = try DiskMapRefinementFixture.configuration()
            small.overviewStyle = style
            XCTAssertEqual(small.overview(expanded: false), small)
        }
    }

    func testCrowdedOrbitKeepsOverviewSeparateFromExpandedMap() throws {
        let suite = "crowded-storage-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let names = (1...48).map { "Batch " + String($0) } + folders
        let slice = try DenseDiskMapFixture.slice(rootName: "Studio Files", folders: names)
        for expanded in [false, true] {
            let store = try OverviewFixture.store(slice: slice)
            if expanded { store.expandedChart = .overviewMap }
            let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store)
                .defaultAppStorage(defaults).environment(\.colorScheme, .dark),
                size: CGSize(width: 1380, height: 900), appearance: NSAppearance(named: .darkAqua))
            defer { window.contentView = nil }
            let maps = AppLibraryFixture.views(host).compactMap { ($0 as? OverviewMapNSView)?.map }
            let map = try XCTUnwrap(maps.max { $0.bounds.width < $1.bounds.width })
            XCTAssertEqual(map.configuration?.overviewStyle, .orbit)
            if expanded {
                XCTAssertEqual(map.regions.count, names.count)
            } else {
                XCTAssertTrue((13...37).contains(map.regions.count))
                let last = try XCTUnwrap(map.regions.last)
                XCTAssertTrue(last.part.node.isMapSummary)
                XCTAssertLessThan(Double(last.part.node.alloc), Double(try XCTUnwrap(slice.root).alloc) * 0.2)
            }
            XCTAssertEqual(map.regions.filter { $0.part.node.isMapSummary }.count, expanded ? 0 : 1)
            XCTAssertEqual(map.regions.reduce(UInt64(0)) { $0 + $1.part.node.alloc }, slice.root?.alloc)
            XCTAssertEqual(store.overviewSlice?.root?.children?.count, names.count)
            try capture(host, named: expanded ? "orbit-expanded.png" : "orbit-compact.png")
        }
    }

    func testCellsAreBatchedAndTheirGapsStillBelongToTheCorrectItem() throws {
        var config = try DenseDiskMapFixture.configuration(mode: .sunburst)
        let surface = OverviewMapNSView(frame: CGRect(x: 0, y: 0, width: 704, height: 430))
        let map = surface.map
        defer { surface.detach() }
        for style in [OverviewStyle.mosaic, .orbit, .rings, .orbit, .mosaic, .flow] {
            config.overviewStyle = style
            surface.configure(config, enabled: true)
            surface.layoutSubtreeIfNeeded()
            XCTAssertNil(map.hovered)
            guard style.patterned else {
                XCTAssertTrue(map.regionLayers.allSatisfy { $0.mapDetail == nil || style == .flow })
                continue
            }
            XCTAssertEqual(map.regions.count, 12)
            let center = CGPoint(x: map.bounds.midX, y: map.bounds.midY)
            if style == .orbit { XCTAssertNil(map.region(at: center)) }
            let builds = map.geometryBuilds
            for (index, region) in map.regions.enumerated() {
                XCTAssertEqual(region.part.depth, 1)
                let path = region.shapeBounds
                XCTAssertTrue(map.bounds.contains(path))
                let angle = (region.part.start + region.part.end) * 0.5
                let radius = OverviewPattern.outerRadius(map.bounds.size) * 0.77
                let point = style == .orbit
                    ? CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
                    : CGPoint(x: path.midX, y: path.midY)
                XCTAssertEqual(map.region(at: point), index)
                let detail = try XCTUnwrap(map.regionLayers[index].mapDetail)
                XCTAssertLessThanOrEqual(detail.sublayers?.count ?? 0, 5)
                map.highlight(index, animated: false, controlsCursor: false)
                if index < surface.rows.count {
                    XCTAssertEqual(surface.rows[index].part.path, region.part.path)
                    XCTAssertTrue(surface.rows[index].linkedHighlight)
                }
                XCTAssertTrue(detail === map.regionLayers[index].mapDetail)
            }
            XCTAssertEqual(map.geometryBuilds, builds)
        }
    }

    func testStorageStyleDoesNotOverrideBrowseMode() throws {
        let suite = "independent-maps-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let slice = try DenseDiskMapFixture.slice(rootName: "Studio Files", folders: folders)
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            defaults.set(OverviewStyle.mosaic.rawValue, forKey: "storage.mapStyle")
            defaults.set(mode.rawValue, forKey: "explore.mode")
            let store = try OverviewFixture.store(slice: slice)
            store.section = .explore
            store.path = slice.path
            store.slice = slice
            let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store)
                .defaultAppStorage(defaults).environment(\.colorScheme, .dark),
                size: CGSize(width: 1380, height: 900), appearance: NSAppearance(named: .darkAqua))
            defer { window.contentView = nil }
            let map = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
            XCTAssertEqual(map.configuration?.mode, mode)
            XCTAssertEqual(map.configuration?.overviewStyle, .rings)
            XCTAssertFalse(map.regions.isEmpty)
            try capture(host, named: "browse-\(mode.title).png")
        }
    }

    private func capture(_ host: NSView, named name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
    }
}
