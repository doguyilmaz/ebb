import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class OverviewWindowLayoutTests: XCTestCase {
    func testDefaultStoragePaneHasNoOuterScrollerAtTheSmallestSupportedContentSize() throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for size in [CGSize(width: 1112, height: 704), CGSize(width: 1292, height: 864)] {
              for dense in [false, true] {
                let store = try OverviewFixture.store(slice: dense ? DenseDiskMapFixture.slice() : nil)
                let host = NSHostingView(rootView: OverviewView(store: store).frame(width: size.width, height: size.height).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                host.frame.size = size
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                XCTAssertFalse(SourcesFixture.views(host).contains { $0 is NSScrollView }, "The default landing pane must fit without scrolling")
                let map = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
                XCTAssertGreaterThanOrEqual(map.bounds.height, 360, "The main scan should be a readable primary visualization, not a thumbnail")
                let labels = ["Storage", "Disk details", "available", "Low space", "Ready to review", "Review files", "What is taking up space", "How old the data is", "Over 3 years", "More about this scan"]
                let words = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels {
                    let rect = try XCTUnwrap(words[label], "Visible landing label: " + label)
                    XCTAssertTrue(host.bounds.insetBy(dx: -1, dy: -1).contains(rect), label)
                }
                let mapTitle = try XCTUnwrap(words["What is taking up space"]), reviewTitle = try XCTUnwrap(words["Ready to review"])
                XCTAssertEqual(mapTitle.minY, reviewTitle.minY, accuracy: 2, "The two sides of the shared workspace must share a heading baseline")
                if let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("storage-\(dense ? "dense" : "default")-\(Int(size.width))-\(appearance).png"))
                }
              }
            }
        }
    }
    func testMissingMapShowsAUsefulRecoveryStateInsteadOfAnEndlessSpinner() throws {
        let store = try OverviewFixture.store(); store.overviewSlice = nil; store.ages = nil; store.findings = []; store.reclaimable = 0
        let (host, window) = AppLibraryFixture.mount(OverviewView(store: store).buttonStyle(EbbButtonStyle()))
        defer { window.contentView = nil }
        let labels = ["Folder map unavailable", "Browse", "No removable files", "No allocated file data", "More about this scan"]
        let frames = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(frames[label], label) }
        XCTAssertFalse(AppLibraryFixture.views(host).contains { $0 is NSProgressIndicator || $0 is NSScrollView })
    }
    func testExpandedOptionalScanDetailsStillHaveAScroller() throws {
        let host = NSHostingView(rootView: OverviewView(store: try OverviewFixture.store(), showDetails: true).frame(width: 1112, height: 704))
        host.frame.size = CGSize(width: 1112, height: 704)
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.contentView = host
        defer { window.contentView = nil }; host.layoutSubtreeIfNeeded()
        XCTAssertTrue(SourcesFixture.views(host).contains { $0 is NSScrollView })
    }
}
