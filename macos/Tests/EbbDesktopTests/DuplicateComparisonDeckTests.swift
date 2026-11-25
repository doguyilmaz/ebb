import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateComparisonDeckTests: XCTestCase {
    func testFourFileOnlyRowsFitInTheCompactComparison() async throws {
        let group = group("Session tracking and invoices — İstanbul 東京", extension: "dat")
        let (host, window) = mount([group], choices: DuplicateChoices(), width: 1064, height: 454)
        defer { window.contentView = nil }
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
        let fourth = table.rect(ofRow: 3)
        XCTAssertGreaterThan(fourth.height, 0)
        XCTAssertGreaterThanOrEqual(table.visibleRect.maxY, fourth.maxY, "The compact file comparison should make room for four complete copy rows")
    }

    func testSwitchingToMediaKeepsTheNativeListTopAndRestoresEachMatchPosition() async throws {
        let file = group("Session tracking and invoices — İstanbul 東京", extension: "dat")
        let media = group("Travel photos from København", extension: "png", stamped: true)
        let choices = DuplicateChoices()
        let (host, window) = mount([file, media], choices: choices, width: 1064, height: 454, dark: true)
        defer { window.contentView = nil }
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
        let scroll = try XCTUnwrap(table.enclosingScrollView)
        let before = scroll.convert(scroll.bounds, to: host)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 240))
        scroll.reflectScrolledClipView(scroll.contentView)
        let filePosition = scroll.contentView.bounds.minY
        XCTAssertGreaterThan(filePosition, 200)
        choices.selectedGroupID = media.id
        await Task.yield()
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })
        let after = scroll.convert(scroll.bounds, to: host)
        XCTAssertEqual(host.isFlipped ? after.minY : after.maxY, host.isFlipped ? before.minY : before.maxY, accuracy: 1)
        XCTAssertGreaterThan(before.height - after.height, 30, "Media should use the bottom of the inspector")
        XCTAssertEqual(scroll.contentView.bounds.minY, 0, accuracy: 1)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 120))
        scroll.reflectScrolledClipView(scroll.contentView)
        let mediaPosition = scroll.contentView.bounds.minY
        XCTAssertGreaterThan(mediaPosition, 90)
        choices.selectedGroupID = file.id
        await Task.yield()
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds.minY, filePosition, accuracy: 1)
        choices.selectedGroupID = media.id
        await Task.yield()
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds.minY, mediaPosition, accuracy: 1)
    }

    private func mount(_ groups: [DuplicateGroup], choices: DuplicateChoices, width: CGFloat, height: CGFloat, dark: Bool = false) -> (NSHostingView<some View>, NSWindow) {
        let result = DuplicateResult(root: "/SampleDisk", time: "fixture", groups: groups, verification: "stable-files-v1")
        let view = DuplicateComparisonWorkspace(result: result, matches: groups, choices: choices, reveal: { _ in })
            .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper)
        let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: width, height: height))
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        host.layoutSubtreeIfNeeded()
        return (host, window)
    }

    private func group(_ name: String, extension suffix: String, stamped: Bool = false, count: Int = 12) -> DuplicateGroup {
        let size: UInt64 = 4_000_000
        let modified: Int64 = 1_700_000_000
        return DuplicateGroup(size: size, copies: (0..<count).map { index in
            let stamp = stamped ? DuplicateFileStamp(dev: 1, ino: UInt64(index + 1), size: Int64(size), modified: modified, changed: 1, mode: 420, links: 1) : nil
            return DuplicateCopy(path: "/SampleDisk/Creative projects/Copied media from İstanbul and 東京/Catalog \(index)/\(name).\(suffix)",
                mtime: modified, bytes: index == 0 ? 0 : size, stamp: stamp)
        })
    }
}
