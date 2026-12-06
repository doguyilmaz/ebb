import AppKit
import Combine
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppLibraryReturnTests: XCTestCase {
    func testReturningBeforeCancellationFinishesChecksTheVisibleApp() async throws {
        let token = "ebb.library-handoff.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: token))
        defer { defaults.removePersistentDomain(forName: token) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let store = EbbStore(appsState: InstalledAppsState(preferences: defaults))
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session))
        store.engineCapabilities = ["direct-app-inspection-v1"]
        let first = ApplicationMetadata(name: "First", bundleId: "test.first", path: "/fixture/First.app")
        let other = ApplicationMetadata(name: "Other", bundleId: "test.other", path: "/fixture/Other.app")
        store.appsState.replaceCatalogue(.init(apps: [first, other], complete: true))
        store.appsState.selectApp(first.path, revealing: true)
        store.section = .apps
        XCTAssertTrue(store.appInspection.phase.canStop)
        // Do not yield: the previous job cannot have finished retiring.
        store.showAppsPage(.leftovers)
        XCTAssertNil(store.selectedAppForInspection)
        store.showAppsPage(.library)
        XCTAssertTrue(store.appInspection.phase.canStop)
        XCTAssertEqual(store.appInspection.phase.path, first.path)
        XCTAssertNil(store.appInspection.phase.ready)

        store.appInspection.stopCheck()
        store.showAppsPage(.library)
        store.inspectApplication(first)
        XCTAssertFalse(store.appInspection.phase.canStop, "A redraw on the same tab must respect an explicit Stop")
        store.section = .overview
        store.showApplicationFromReview(.init(name: other.name, path: other.path, bundleId: other.bundleId, applicationMissing: false, complete: true))
        XCTAssertTrue(store.appInspection.phase.canStop)
        XCTAssertEqual(store.appInspection.phase.path, other.path)

        store.showAppsPage(.updates)
        store.appsState.pendingURL = URL(fileURLWithPath: first.path)
        store.showAppsPage(.library)
        XCTAssertNil(store.selectedAppForInspection)
        XCTAssertFalse(store.appInspection.phase.canStop, "Wait for the dropped app's identity to be resolved")
        await store.appInspection.stop()
    }

    func testTabsPublishOnlyTheirOwnChangesAndStillOpenAppsFromStorage() {
        let store = EbbStore()
        store.showAppsPage(.leftovers)
        XCTAssertEqual(store.section, .apps)
        var workspaceChanges = 0
        var tabChanges = 0
        var brewChanges = 0
        let subscriptions = [
            store.objectWillChange.sink { workspaceChanges += 1 },
            store.appsState.$page.dropFirst().sink { _ in tabChanges += 1 },
            store.brewState.objectWillChange.sink { brewChanges += 1 }
        ]
        withExtendedLifetime(subscriptions) {
            store.showAppsPage(.library)
            XCTAssertEqual(store.appsState.page, .library)
            XCTAssertEqual(tabChanges, 1)
            XCTAssertEqual(workspaceChanges, 0)
            XCTAssertEqual(brewChanges, 0)
            store.showAppsPage(.library)
            XCTAssertEqual(tabChanges, 1)
            XCTAssertEqual(workspaceChanges, 0)
            store.section = .overview
            store.showAppsPage(.library)
            XCTAssertEqual(store.section, .apps)
            XCTAssertEqual(tabChanges, 1)
        }
    }

    func testOpeningSecondaryPagesDefersLibraryUntilFirstVisit() throws {
        for (firstPage, width) in [(AppsPage.updates, 900.0), (.leftovers, 1112.0)] {
            let suite = "ebb.library-entry.\(UUID())"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let state = InstalledAppsState(preferences: defaults)
            let store = EbbStore(appsState: state)
            store.apps = (0..<128).map { AppLibraryFixture.app($0) }
            store.showAppsPage(firstPage)
            let (host, window) = AppLibraryFixture.mount(InstalledAppsView(store: store, activity: AppActivity(runningPaths: [])),
                                                        size: CGSize(width: width, height: 704))
            defer { window.contentView = nil }
            func libraryTable() -> NSTableView? {
                host.layoutSubtreeIfNeeded()
                return AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }
                    .first { $0.delegate is InstalledAppsListCoordinator }
            }
            XCTAssertNil(libraryTable(), firstPage.rawValue)
            store.showAppsPage(.library)
            let firstTable = try XCTUnwrap(libraryTable())
            let scroll = try XCTUnwrap(firstTable.enclosingScrollView)
            let viewport = scroll.convert(scroll.bounds, to: host)
            XCTAssertTrue(host.bounds.contains(viewport))
            XCTAssertGreaterThan(viewport.height, firstTable.rowHeight)
            XCTAssertEqual(firstTable.numberOfRows, 128)
            store.showAppsPage(firstPage)
            host.layoutSubtreeIfNeeded()
            XCTAssertFalse(firstTable.isEnabled)
            let previousSelection = state.selectedPath
            firstTable.selectRowIndexes(IndexSet(integer: 64), byExtendingSelection: false)
            XCTAssertEqual(state.selectedPath, previousSelection)
            store.showAppsPage(.library)
            XCTAssertTrue(libraryTable() === firstTable)
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), viewport)
            XCTAssertTrue(firstTable.isEnabled)
            XCTAssertEqual(firstTable.selectedRow, state.listing.row(for: previousSelection))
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
            store.apps = (0..<2048).map { AppLibraryFixture.app($0) }
            let selection = try XCTUnwrap(state.selectedPath)
            let top = try XCTUnwrap(state.listing.entries.dropFirst(1700).first).path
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
            store.apps += [AppLibraryFixture.app(2048), AppLibraryFixture.app(2049)]
            host.rootView = page
            let after = try browser()
            XCTAssertFalse(before === after)
            XCTAssertEqual(after.contentView.bounds.minY, try rowTop(after, path: top) + 9, accuracy: 1, layout.title)
            XCTAssertEqual(state.selectedPath, selection)
            let document = try XCTUnwrap(after.documentView)
            let realized = AppLibraryFixture.views(document).compactMap { view in
                (view as? InstalledAppListCell)?.representedPath ?? (view as? AppGridTile)?.representedPath
            }
            XCTAssertTrue(realized.contains(top), "The row under the restored viewport must be on screen")
            XCTAssertLessThan(realized.count, 40, "Offscreen apps must not require a cell")
            print("APP_LIBRARY_RETURN layout=\(layout.rawValue) entries=\(state.listing.entries.count) realized=\(realized.count)")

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
