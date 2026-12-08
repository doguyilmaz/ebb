import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppPageRetentionTests: XCTestCase {
    func testNativeLibraryTableAndViewportSurviveEveryAppPage() throws {
        let store = EbbStore()
        store.appsState.replaceInventory((0..<3).map { AppLibraryFixture.app($0) })
        let (host, window) = AppLibraryFixture.mount(InstalledAppsView(store: store, activity: AppActivity(runningPaths: [])))
        defer { window.contentView = nil }
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
        let scroll = try XCTUnwrap(table.enclosingScrollView)
        let frame = scroll.convert(scroll.bounds, to: host)
        for page in [AppsPage.library, .leftovers, .updates, .library] {
            store.appsState.page = page
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frame)
            XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })
        }
    }

}
