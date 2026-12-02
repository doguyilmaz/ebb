import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppLibraryReturnTests: XCTestCase {
    func testOpeningSecondaryPagesDefersLibraryUntilFirstVisit() throws {
        for firstPage in [AppsPage.updates, .leftovers] {
            let suite = "ebb.library-entry.\(UUID())"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let state = InstalledAppsState(preferences: defaults)
            let store = EbbStore(appsState: state)
            store.apps = (0..<128).map { AppLibraryFixture.app($0) }
            store.showAppsPage(firstPage)
            let (host, window) = AppLibraryFixture.mount(InstalledAppsView(store: store, activity: AppActivity(runningPaths: [])))
            defer { window.contentView = nil }
            func libraryTable() -> NSTableView? {
                host.layoutSubtreeIfNeeded()
                return AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }
                    .first { $0.delegate is InstalledAppsListCoordinator }
            }
            XCTAssertNil(libraryTable(), firstPage.rawValue)
            store.showAppsPage(.library)
            let firstTable = try XCTUnwrap(libraryTable())
            XCTAssertEqual(firstTable.numberOfRows, 128)
            store.showAppsPage(firstPage)
            host.layoutSubtreeIfNeeded()
            store.showAppsPage(.library)
            XCTAssertTrue(libraryTable() === firstTable)
        }
    }

    func testReturnKeepsReadingPositionInListAndIcons() throws {
        for layout in AppLibraryLayout.allCases {
            let suite = "ebb.library-return.\(UUID())"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let state = InstalledAppsState(preferences: defaults)
            state.layout = layout
            let store = EbbStore(appsState: state)
            store.apps = (0..<128).map { AppLibraryFixture.app($0) }
            let selection = try XCTUnwrap(state.selectedPath)
            let top = try XCTUnwrap(state.listing.entries.dropFirst(70).first).path
            let page = AnyView(InstalledAppsView(store: store, activity: AppActivity(runningPaths: []))
                .frame(width: 1112, height: 704))
            let (host, window) = AppLibraryFixture.mount(page)
            defer { window.contentView = nil }
            func browser() throws -> NativeFileScrollView {
                window.layoutIfNeeded()
                host.layoutSubtreeIfNeeded()
                return try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NativeFileScrollView }.first {
                    $0.documentView is InstalledAppsGridView || ($0.documentView as? NSTableView)?.delegate is InstalledAppsListCoordinator
                })
            }
            func rowTop(_ scroll: NativeFileScrollView, path: String) throws -> CGFloat {
                let row = try XCTUnwrap(state.listing.row(for: path))
                if let table = scroll.documentView as? NSTableView { return table.rect(ofRow: row).minY }
                let grid = try XCTUnwrap(scroll.documentView as? InstalledAppsGridView)
                return try XCTUnwrap(grid.layoutAttributesForItem(at: IndexPath(item: row, section: 0))).frame.minY
            }

            let before = try browser()
            before.restore(to: try rowTop(before, path: top) + 9)
            before.layoutSubtreeIfNeeded()
            XCTAssertEqual(before.contentView.bounds.minY, try rowTop(before, path: top) + 9, accuracy: 1)
            host.rootView = AnyView(Color.clear)
            host.layoutSubtreeIfNeeded()
            store.apps += [AppLibraryFixture.app(128), AppLibraryFixture.app(129)]
            host.rootView = page
            let after = try browser()
            XCTAssertFalse(before === after)
            XCTAssertEqual(after.contentView.bounds.minY, try rowTop(after, path: top) + 9, accuracy: 1, layout.title)
            XCTAssertEqual(state.selectedPath, selection)

            host.rootView = AnyView(Color.clear)
            host.layoutSubtreeIfNeeded()
            state.selectApp(selection, revealing: true)
            host.rootView = page
            let reopened = try browser()
            let selectedTop = try rowTop(reopened, path: selection)
            XCTAssertLessThanOrEqual(reopened.documentVisibleRect.minY, selectedTop + 1, layout.title)
            XCTAssertGreaterThan(reopened.documentVisibleRect.maxY, selectedTop, layout.title)
        }
    }
}
