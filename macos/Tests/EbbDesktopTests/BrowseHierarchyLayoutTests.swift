import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowseHierarchyLayoutTests: XCTestCase {
    func testRectangularMapsDistinguishFilesInsideASingleBranch() throws {
        let suite = "ebb.browse-branch." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let folder = "Client projects — Müşteri arşivi 東京"
        let slice = try DenseDiskMapFixture.slice(folders: [folder])
        for mode in [ExplorerMode.treemap, .icicle] {
            defaults.set(mode.rawValue, forKey: "explore.mode")
            for width in [1112.0, 1292.0] {
                for dark in [false, true] {
                    let store = try OverviewFixture.store()
                    store.section = .explore
                    store.path = slice.path
                    store.slice = slice
                    let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                    let content = ExploreView(store: store).defaultAppStorage(defaults).buttonStyle(EbbButtonStyle())
                        .environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper)
                    let (host, window) = AppLibraryFixture.mount(content, size: CGSize(width: width, height: 704), appearance: appearance)
                    defer { window.contentView = nil }
                    let map = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
                    let paths = (16...18).map { slice.path + "/" + folder + "/Project-\($0).bin" }
                    let layers = try paths.map { try XCTUnwrap(map.renderingLayer(for: $0) as? DiskMapLayer, $0) }
                    let fills = try layers.map { try XCTUnwrap($0.fillColor.flatMap(NSColor.init(cgColor:))) }
                    let index = try XCTUnwrap(map.regions.firstIndex { $0.part.path == paths[0] })
                    map.highlight(index, animated: false)
                    let row = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DiskMapRowHighlightView }.first)
                    if let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] {
                        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                        host.cacheDisplay(in: host.bounds, to: bitmap)
                        let name = "browse-single-\(mode.rawValue)-\(Int(width))-\(dark ? "dark" : "light").png"
                        try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                            .write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
                    }
                    XCTAssertEqual(Set(fills).count, paths.count, "\(mode) \(width) dark=\(dark)")
                    XCTAssertEqual(layers[0].lineWidth, 2)
                    XCTAssertEqual(layers[1].lineWidth, 0.6)
                    XCTAssertTrue(layers.allSatisfy { $0.opacity == 1 })
                    XCTAssertEqual(layers[0].nameText?.truncationMode, .middle)
                    XCTAssertTrue(row.linkedHighlight)
                    if mode == .icicle {
                        let parent = try XCTUnwrap(map.regions.first { $0.isBranch })
                        XCTAssertLessThan(parent.shapeBounds.width, map.bounds.width / 3)
                        let names = try layers.map { try XCTUnwrap($0.nameText) }
                        let values = layers.map(\.sizeText)
                        XCTAssertEqual(values.compactMap { $0 }.count, paths.count)
                        for ((path, name), amount) in zip(zip(paths, names), values) {
                            guard let amount else { continue }
                            let region = try XCTUnwrap(map.regions.first { $0.part.path == path })
                            XCTAssertFalse(amount.isHidden)
                            XCTAssertEqual(amount.string as? String, DiskFormat.bytes(region.part.node.alloc))
                            XCTAssertEqual(amount.alignmentMode, .right)
                            XCTAssertEqual(amount.frame.minY, name.frame.minY, accuracy: 0.001)
                            XCTAssertGreaterThan(amount.frame.minX, name.frame.maxX)
                            XCTAssertTrue(region.labelRect.contains(amount.frame))
                        }
                        if let first = values.first ?? nil, let last = values.last ?? nil {
                            XCTAssertEqual(first.frame.maxX, last.frame.maxX, accuracy: 0.001)
                        }
                    }
                }
            }
        }
    }

    func testDeepNavigationAndLongContentsKeepSizeColumnsAligned() throws {
        let suite = "ebb.browse-hierarchy." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            defaults.set(mode.rawValue, forKey: "explore.mode")
            for width in [1112.0, 1292.0] {
                for dark in [false, true] {
                    let store = try OverviewFixture.store()
                    let path = "/SampleDisk/Creative projects/Client 東京/Archive/2026/Print/Final"
                    let data: [String: Any] = ["path": path, "root": ["id": 99, "name": "Final", "kind": 0, "alloc": 8_000_000_000, "unique": 8_000_000_000, "files": 123458, "children": [
                        ["id": 1, "name": "Client projects — Müşteri arşivi 東京 — final deliverables and design references", "kind": 0, "alloc": 5_000_000_000, "unique": 5_000_000_000, "files": 123456],
                        ["id": 2, "name": "Photographs and production source material — final masters.zip", "kind": 1, "alloc": 2_000_000_000, "unique": 2_000_000_000, "files": 1],
                        ["id": 0, "name": "1 small file", "kind": 4, "alloc": 1_000_000_000, "unique": 1_000_000_000, "files": 1]
                    ]]]
                    store.path = path; store.slice = try JSONDecoder().decode(DiskSlice.self, from: JSONSerialization.data(withJSONObject: data))
                    let (host, window) = AppLibraryFixture.mount(ExploreView(store: store).defaultAppStorage(defaults).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper), size: CGSize(width: width, height: 704))
                    defer { window.contentView = nil }
                    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua); host.layoutSubtreeIfNeeded()
                    let labels = ["Up", "SampleDisk", "2026", "Print", "Final", "Contents", "Largest first", "Folder details", "5 GB", "2 GB", "1 GB"]
                    var words = try RenderedViewText.frames(in: host, labels: labels)
                    let navigation = CGRect(x: 0, y: 0, width: width, height: 114)
                    words.merge(try RenderedViewText.frames(in: host, labels: ["SampleDisk"], region: navigation)) { first, _ in first }
                    for label in labels { XCTAssertNotNil(words[label], "\(mode) \(width) dark=\(dark): \(label)") }
                    let rows = SourcesFixture.views(host).compactMap { $0 as? DiskMapRowHighlightView }
                    XCTAssertEqual(rows.count, 3)
                    let map = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
                    let mapFrame = map.convert(map.bounds, to: host)
                    for row in rows {
                        let frame = row.convert(row.bounds, to: host)
                        XCTAssertGreaterThanOrEqual(frame.width, 290)
                        XCTAssertGreaterThan(frame.height, 60)
                        XCTAssertTrue(host.bounds.contains(frame)); XCTAssertFalse(frame.intersects(mapFrame))
                    }
                    // OCR is limited to the list for values that also occur in chart labels.
                    let listRegion = CGRect(x: width - 24 - 370, y: 130, width: 370, height: 520)
                    let values = try RenderedViewText.frames(in: host, labels: ["5 GB", "2 GB", "1 GB"], region: listRegion)
                    let boxes = try ["5 GB", "2 GB", "1 GB"].map { try XCTUnwrap(values[$0]) }
                    let edges = try RenderedHeadingPixels.trailingEdges(in: host, headings: boxes)
                    XCTAssertEqual(edges[0], edges[1], accuracy: 2); XCTAssertEqual(edges[1], edges[2], accuracy: 2)
                    if let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] {
                        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("browse-deep-\(mode.rawValue)-\(Int(width))-\(dark ? "dark" : "light").png"))
                    }
                }
            }
        }
    }
}
