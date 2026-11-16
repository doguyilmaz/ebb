import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ExploreFolderListLayoutTests: XCTestCase {
    func testChartSideListKeepsNamesValuesSelectionAndSummariesInBothAppearances() throws {
        let root = try DiskMapRefinementFixture.configuration().root
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let store = try OverviewFixture.store(); store.path = "/SampleDisk"
            store.selectedPaths = ["/SampleDisk/Work"]
            let host = NSHostingView(rootView: ExploreFolderList(store: store, state: store.exploreState, root: root, unique: false, age: false, now: 1_800_000_000, open: { _ in }).frame(width: 370, height: 566).environment(\.colorScheme, scheme).background(EbbTheme.paper))
            host.frame.size = CGSize(width: 370, height: 566)
            let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
            defer { window.contentView = nil }; host.layoutSubtreeIfNeeded()
            let scroll = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? NSScrollView }.first)
            XCTAssertEqual(scroll.verticalScroller?.controlSize, .small); XCTAssertEqual(scroll.scrollerStyle, .overlay)
            let labels = ["Contents", "Shared.dat", "Work", "2 small files", "Browse contents", "Folder details"]
            let words = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(words[label], label) }
            XCTAssertEqual(store.selectedPaths, ["/SampleDisk/Work"])
            if let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("explore-contents-\(name).png"))
            }
        }
    }
}
