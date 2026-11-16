import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ExplorerPendingLayoutTests: XCTestCase {
    func testPendingFolderFeedbackKeepsTheSameChartListAndControlsInPlace() throws {
        let suite = "ebb.explorer-pending." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for expanded in [false, true] {
          for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            defaults.set(mode.rawValue, forKey: "explore.mode")
            for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                for width in [1112.0, 1292.0] {
                    let store = try OverviewFixture.store(); store.path = "/SampleDisk"; store.slice = store.overviewSlice
                    let content = Group {
                        if expanded { ExpandedChartPane(store: store, chart: .explorer) }
                        else { ExploreView(store: store) }
                    }
                    let host = NSHostingView(rootView: content.frame(width: width, height: 704).defaultAppStorage(defaults).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                    host.frame.size = CGSize(width: width, height: 704)
                    let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                    window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                    defer { window.contentView = nil }; host.layoutSubtreeIfNeeded()
                    let map = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
                    XCTAssertEqual(map.configuration?.mode, mode)
                    let chartFrame = map.convert(map.bounds, to: host), builds = map.geometryBuilds
                    let scrollFrames = SourcesFixture.views(host).compactMap { $0 as? NSScrollView }.map { ($0, $0.convert($0.bounds, to: host)) }
                    let labels = expanded ? ["Rings", "Blocks", "Columns"] : ["Rings", "Blocks", "Columns", "List", "Large files", "Contents", "Folder details"]
                    let original = try RenderedViewText.frames(in: host, labels: labels)
                    let beforeBitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: beforeBitmap)
                    let pixels = try Dictionary(uniqueKeysWithValues: labels.map { label in
                        let rectangle = try XCTUnwrap(original[label]).insetBy(dx: -4, dy: -4)
                        return (label, try RenderedViewPixels.bytes(in: beforeBitmap, pointSize: host.bounds.size, topRect: rectangle))
                    })
                    let name = "explorer-\(expanded ? "expanded" : "workspace")-\(mode.rawValue)-\(Int(width))-\(appearance)"
                    try render(host, name: name + "-ready")
                    store.pendingFolderPath = "/SampleDisk/Archive Studio"; host.layoutSubtreeIfNeeded()
                    XCTAssertTrue(SourcesFixture.views(host).contains { $0 === map })
                    XCTAssertEqual(map.convert(map.bounds, to: host), chartFrame); XCTAssertEqual(map.geometryBuilds, builds)
                    for (scroll, frame) in scrollFrames { XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frame) }
                    let pending = try RenderedViewText.frames(in: host, labels: labels + ["Opening Archive Studio"])
                    XCTAssertNotNil(pending["Opening Archive Studio"], name)
                    let afterBitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: afterBitmap)
                    for label in labels {
                        let rectangle = try XCTUnwrap(original[label]).insetBy(dx: -4, dy: -4)
                        XCTAssertNotNil(pending[label], name + " · " + label)
                        // OCR locates the label; exact pixels in the same fixed
                        // rectangle establish that its rendering did not move.
                        XCTAssertEqual(try RenderedViewPixels.bytes(in: afterBitmap, pointSize: host.bounds.size, topRect: rectangle), try XCTUnwrap(pixels[label]), name + " · " + label)
                    }
                    try render(host, name: name + "-pending")
                }
            }
        }
        }
    }
    private func render(_ view: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_EXPLORER_INTERACTION_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds)); view.cacheDisplay(in: view.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
