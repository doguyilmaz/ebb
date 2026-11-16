import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ConnectionFindingsReviewTests: XCTestCase {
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
