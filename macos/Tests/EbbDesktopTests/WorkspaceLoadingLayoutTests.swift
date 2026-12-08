import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class WorkspaceLoadingLayoutTests: XCTestCase {
    func testLoadingDoesNotPushTheStatusLocationSideways() async throws {
        let store = try OverviewFixture.store()
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store), size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        let footer = CGRect(x: 88, y: 704, width: 1112, height: 36)
        let original = try XCTUnwrap(try RenderedViewText.frames(in: host, labels: ["SampleDisk"], region: footer)["SampleDisk"])
        let label = original.insetBy(dx: -1, dy: -2)
        let pixels = try capture(host, region: label)
        for loading in [true, false, true, false] {
            store.loading = loading
            host.layoutSubtreeIfNeeded()
            let current = try XCTUnwrap(try RenderedViewText.frames(in: host, labels: ["SampleDisk"], region: footer)["SampleDisk"])
            XCTAssertEqual(current.minY, original.minY, accuracy: 1)
            XCTAssertEqual(try capture(host, region: label), pixels, "Loading must not move or repaint the status location")
        }
        await store.stop()
    }

    private func capture(_ host: NSView, region: CGRect) throws -> Data {
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return try RenderedViewPixels.bytes(in: bitmap, pointSize: host.bounds.size, topRect: region)
    }
}
