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
        for loading in [true, false, true, false] {
            store.loading = loading
            host.layoutSubtreeIfNeeded()
            let current = try XCTUnwrap(try RenderedViewText.frames(in: host, labels: ["SampleDisk"], region: footer)["SampleDisk"])
            XCTAssertEqual(current.minX, original.minX, accuracy: 1, "Loading must not insert space ahead of the status location")
            XCTAssertEqual(current.minY, original.minY, accuracy: 1)
        }
        await store.stop()
    }
}
