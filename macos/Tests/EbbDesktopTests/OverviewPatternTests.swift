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
            defaults.set(style == .mosaic ? nil : style.rawValue, forKey: "storage.mapStyle")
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
                    if let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] {
                        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                        host.cacheDisplay(in: host.bounds, to: bitmap)
                        let name = "overview-\(style.rawValue)-\(Int(size.width))-\(dark ? "dark" : "light").png"
                        try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                            .write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
                    }
                }
            }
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
            if let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: directory).appendingPathComponent("browse-\(mode.title).png"))
            }
        }
    }
}
