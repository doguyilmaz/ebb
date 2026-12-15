import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct AppLibraryRegressionTests {
    @Test func returningToAnApplicationRetainsTheFilesTheUserChoseToKeep() throws {
        let store = EbbStore()
        let activity = AppActivity(runningPaths: [])
        let first = AppLibraryFixture.app(0)
        let second = AppLibraryFixture.app(1)
        store.apps = [first, second]
        let (host, window) = AppLibraryFixture.mount(InstalledAppDetail(store: store, activity: activity, app: first).id(first.path))
        defer { window.contentView = nil }
        let outline = try #require(AppLibraryFixture.views(host).compactMap { $0 as? NSOutlineView }.first)
        let original = try #require(outline.delegate as? AppFilesOutlineCoordinator)
        original.selection.wrappedValue = [first.path]
        host.rootView = AnyView(InstalledAppDetail(store: store, activity: activity, app: second).id(second.path).frame(width: 1112, height: 704))
        host.layoutSubtreeIfNeeded()
        host.rootView = AnyView(InstalledAppDetail(store: store, activity: activity, app: first).id(first.path).frame(width: 1112, height: 704))
        host.layoutSubtreeIfNeeded()
        let returned = try #require(AppLibraryFixture.views(host).compactMap { $0 as? NSOutlineView }.first?.delegate as? AppFilesOutlineCoordinator)
        #expect(returned.selection.wrappedValue == [first.path], "Browsing another app must not reselect data the user chose to keep")
    }

    @Test func clearingASearchRestoresTheSelectedAppWithoutOverwritingUserIntent() throws {
        let suite = "ebb.app-search-regression.\(UUID().uuidString)"
        let preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let state = InstalledAppsState(preferences: preferences)
        let store = EbbStore(appsState: state)
        let first = AppLibraryFixture.app(0, name: "Archive Studio")
        let second = AppLibraryFixture.app(1, name: "Media Studio")
        store.apps = [first, second]; state.selectedPath = first.path
        let (host, window) = AppLibraryFixture.mount(InstalledAppsView(store: store))
        defer { window.contentView = nil }
        state.filter = "Media"; host.layoutSubtreeIfNeeded()
        state.filter = ""; host.layoutSubtreeIfNeeded()
        #expect(state.selectedPath == first.path)
        let list = try #require(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first { !($0 is NSOutlineView) })
        let coordinator = try #require(list.delegate as? InstalledAppsListCoordinator)
        #expect(coordinator.selection.wrappedValue == first.path)
    }

    @Test func dismantlingTheListDisconnectsTheBindingAndRetainedNativeTable() throws {
        weak var released: NSObject?
        var coordinator: InstalledAppsListCoordinator?
        let table = NSTableView()
        let scroll = NSScrollView(); scroll.documentView = table
        autoreleasepool {
            let owner = NSObject(); released = owner
            let value = InstalledAppsListCoordinator(selection: Binding(get: { [owner] in _ = owner; return AppLibraryFixture.app(0).path }, set: { _ in }))
            coordinator = value; value.table = table; table.delegate = value; table.dataSource = value
            value.update(listing: InstalledAppsListing(apps: [AppLibraryFixture.app(0)]), running: [])
        }
        let retained = try #require(coordinator)
        InstalledAppsList.dismantleNSView(scroll, coordinator: retained)
        #expect(released == nil)
        #expect(table.delegate == nil)
        #expect(table.dataSource == nil)
        #expect(retained.numberOfRows(in: table) == 0)
    }

    @Test func firstLayoutSkipsRedundantScrollingButStillRevealsLaterSelections() throws {
        let apps = (0..<80).map { AppLibraryFixture.app($0) }
        let listing = InstalledAppsListing(apps: apps)
        let table = AppListReloadRecorder()
        let coordinator = InstalledAppsListCoordinator(selection: .constant(apps[0].path))
        let scroll = InstalledAppsList.makeScroll(coordinator: coordinator, table: table)
        defer { coordinator.detach() }
        coordinator.update(listing: listing, running: [])
        #expect(table.requestedRows.isEmpty)
        scroll.frame = CGRect(x: 0, y: 0, width: 330, height: 330)
        scroll.layoutSubtreeIfNeeded()
        let reloads = table.reloads
        coordinator.update(listing: listing, running: [])
        #expect(table.reloads == reloads)
        #expect(table.selectedRow == 0)
        coordinator.selection = .constant(apps[70].path)
        coordinator.update(listing: listing, running: [])
        #expect(table.requestedRows.last == 70)
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 3300))
        scroll.reflectScrolledClipView(scroll.contentView)
        coordinator.selection = .constant(apps[0].path)
        coordinator.update(listing: listing, running: [])
        #expect(table.requestedRows.last == 0)
        #expect(table.selectedRow == 0)
    }

    @Test func aRunningStatusRefreshDoesNotPullTheListBackToAnOffscreenSelection() throws {
        let apps = (0..<1000).map { AppLibraryFixture.app($0) }
        let listing = InstalledAppsListing(apps: apps)
        let table = NSTableView(frame: CGRect(x: 0, y: 0, width: 330, height: 330))
        table.headerView = nil; table.rowHeight = 66
        table.addTableColumn(NSTableColumn(identifier: .init("app")))
        let scroll = NSScrollView(frame: table.frame); scroll.documentView = table
        let coordinator = InstalledAppsListCoordinator(selection: .constant(apps[700].path))
        table.delegate = coordinator; table.dataSource = coordinator; coordinator.table = table
        coordinator.update(listing: listing, running: []); scroll.layoutSubtreeIfNeeded()
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 5000)); scroll.reflectScrolledClipView(scroll.contentView)
        let position = scroll.contentView.bounds.minY
        coordinator.update(listing: listing, running: [apps[700].path]); scroll.layoutSubtreeIfNeeded()
        #expect(scroll.contentView.bounds.minY == position)
    }
}
