import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ConnectionFindingsReviewTests: XCTestCase {
    func testSmallReviewFitsLongTitleAndKeepsItsViewportWhenCleared() throws {
        let entry = FindingView(id: "small", ruleId: "cache", title: "Creative workspace 東京 archive with a long name and generated previews", category: "cache", safety: "regenerable", bytes: 1, alloc: 1, why: "Fixture", impact: "Fixture", ignored: true)
        let height = ConnectionFindingsReview.preferredHeight(count: 1)
        for scheme in [ColorScheme.light, .dark] {
            func panel(_ findings: [FindingView]) -> some View {
                ConnectionFindingsReview(findings: findings, enabled: true, height: height) { _ in XCTFail("Rendering cannot restore a finding") }
                    .buttonStyle(EbbButtonStyle()).font(EbbTheme.body(14)).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).environment(\.colorScheme, scheme)
            }
            let (host, window) = AppLibraryFixture.mount(panel([entry]), size: CGSize(width: 460, height: height))
            defer { window.contentView = nil }
            let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
            let frame = scroll.convert(scroll.bounds, to: host)
            let document = try XCTUnwrap(scroll.documentView)
            XCTAssertLessThanOrEqual(document.bounds.height, scroll.contentSize.height + 1, "One two-line title should not need scrolling")
            let text = try RenderedViewText.frames(in: host, labels: ["Hidden from cleanup", "Show again", "Creative workspace"])
            for label in ["Hidden from cleanup", "Show again", "Creative workspace"] { XCTAssertNotNil(text[label], label) }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("findings-small-\(scheme).png"))
            }
            host.rootView = AnyView(panel([]).frame(width: 460, height: height)); host.layoutSubtreeIfNeeded()
            let updatedScroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
            XCTAssertEqual(updatedScroll.convert(updatedScroll.bounds, to: host), frame, "Restoring the last suggestion must not resize the open panel")
            XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["No hidden suggestions remain"])["No hidden suggestions remain"])
        }
    }

    func testLongHiddenSuggestionsRemainBoundedAndReachable() throws {
        let entries = (0..<80).map { FindingView(id: "hidden-\($0)", ruleId: "cache", title: String(repeating: "Creative workspace 東京 archive ", count: 8) + "\($0)", category: "cache", safety: "regenerable", bytes: 1, alloc: 1, why: "Fixture", impact: "Fixture", ignored: true) }
        for scheme in [ColorScheme.light, .dark] {
            let (host, window) = AppLibraryFixture.mount(ConnectionFindingsReview(findings: entries, enabled: true) { _ in XCTFail("Rendering must not change hidden suggestions") }
                .buttonStyle(EbbButtonStyle()).font(EbbTheme.body(14)).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).environment(\.colorScheme, scheme), size: CGSize(width: 460, height: 320))
            defer { window.contentView = nil }
            let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
            let document = try XCTUnwrap(scroll.documentView)
            XCTAssertTrue(host.bounds.contains(scroll.convert(scroll.bounds, to: host)))
            XCTAssertLessThanOrEqual(document.bounds.width, scroll.contentSize.width + 1)
            XCTAssertGreaterThan(document.bounds.height, scroll.contentSize.height * 5)
            let frames = try RenderedViewText.frames(in: host, labels: ["Hidden from cleanup", "Show again"])
            XCTAssertNotNil(frames["Hidden from cleanup"]); XCTAssertNotNil(frames["Show again"])
            scroll.contentView.scroll(to: NSPoint(x: 0, y: document.bounds.height - scroll.contentSize.height))
            scroll.reflectScrolledClipView(scroll.contentView)
            XCTAssertGreaterThan(scroll.contentView.bounds.minY, 0)
            let bottom = try RenderedViewText.frames(in: host, labels: ["Show again"])
            XCTAssertNotNil(bottom["Show again"], "The last long suggestion must retain its action")
        }
    }
}
