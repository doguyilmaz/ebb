import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct AppLibraryBehaviorTests {
    @Test func refreshedChoicesExcludeNewMissingSharedAndProtectedLocations() {
        let app = AppLibraryFixture.app(0)
        let shared = "/SampleDisk/Library/Group Containers/shared"
        let fresh = "/SampleDisk/Library/Caches/new"
        let updated = InstalledApp(name: app.name, bundleId: app.bundleId, path: app.path, bytes: app.bytes, alloc: app.alloc, apple: false, rootOwned: true, executable: app.executable, leftovers: app.leftovers + [.init(path: shared, bytes: 1, alloc: 1), .init(path: fresh, bytes: 1, alloc: 1)], sharedPaths: [shared])
        let kept = AppRemovalState(app: updated, selection: [app.path, app.leftovers[0].path, shared, "/missing"])
        #expect(kept.selected == [app.leftovers[0].path])
        #expect(!kept.selected.contains(fresh))
        #expect(AppRemovalState(app: app, selection: []).selected.isEmpty)
    }

    @Test func removalChoicesAreInMemoryAndPrunedWhenTheAppLeavesTheInventory() {
        let state = InstalledAppsState()
        let store = EbbStore(appsState: state)
        let app = AppLibraryFixture.app(0)
        store.apps = [app]; state.selectedPath = app.path
        state.rememberRemovalChoice([], for: app.path)
        #expect(state.removalChoice(for: app.path) == [])
        store.apps = []
        state.rememberRemovalChoice(["/missing"], for: app.path)
        #expect(state.removalChoice(for: app.path) == nil)
        #expect(state.selectedPath == nil)
        store.apps = [app]
        #expect(state.removalChoice(for: app.path) == nil)
    }

    @Test func explicitlyChoosingASearchResultChangesTheSelectionRestoredAfterSearch() throws {
        let suite = "ebb.app-selection-test.\(UUID().uuidString)"
        let preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let state = InstalledAppsState(preferences: preferences)
        let store = EbbStore(appsState: state)
        let a = AppLibraryFixture.app(0, name: "Archive")
        let b = AppLibraryFixture.app(1, name: "Browser")
        store.apps = [a, b]; state.selectedPath = a.path
        let (host, window) = AppLibraryFixture.mount(InstalledAppsView(store: store))
        defer { window.contentView = nil }
        state.filter = "Browser"; host.layoutSubtreeIfNeeded()
        let coordinator = try #require(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first { !($0 is NSOutlineView) }?.delegate as? InstalledAppsListCoordinator)
        coordinator.selection.wrappedValue = b.path
        state.filter = ""; host.layoutSubtreeIfNeeded()
        #expect(state.selectedPath == b.path)
        state.filter = "no matches"; host.layoutSubtreeIfNeeded()
        #expect(state.selectedPath == b.path)
        state.filter = ""; host.layoutSubtreeIfNeeded()
        #expect(state.selectedPath == b.path)
    }

    @Test func disabledAndDetachedListsCannotChangeTheChosenApp() throws {
        let apps = [AppLibraryFixture.app(0), AppLibraryFixture.app(1)]
        var selected: String? = apps[0].path
        let coordinator = InstalledAppsListCoordinator(selection: Binding(get: { selected }, set: { selected = $0 }))
        let scroll = InstalledAppsList.makeScroll(coordinator: coordinator)
        let table = try #require(coordinator.table)
        coordinator.update(listing: InstalledAppsListing(apps: apps), running: [])
        coordinator.setInteractive(false)
        table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        coordinator.tableViewSelectionDidChange(Notification(name: NSTableView.selectionDidChangeNotification))
        #expect(selected == apps[0].path)
        coordinator.setInteractive(true)
        coordinator.tableViewSelectionDidChange(Notification(name: NSTableView.selectionDidChangeNotification))
        #expect(selected == apps[1].path)
        InstalledAppsList.dismantleNSView(scroll, coordinator: coordinator)
        coordinator.update(listing: InstalledAppsListing(apps: apps), running: [])
        #expect(coordinator.numberOfRows(in: table) == 0)
    }

    @Test func tenThousandAppsKeepVirtualCellsAndRunningUpdatesDoNotReloadTheTable() throws {
        let apps = (0..<10_000).map { AppLibraryFixture.app($0) }
        let listing = InstalledAppsListing(apps: apps)
        let table = AppListReloadRecorder()
        let coordinator = InstalledAppsListCoordinator(selection: .constant(apps[7000].path))
        let scroll = InstalledAppsList.makeScroll(coordinator: coordinator, table: table)
        scroll.frame = CGRect(x: 0, y: 0, width: 330, height: 400); table.frame = scroll.bounds
        let started = ProcessInfo.processInfo.systemUptime
        coordinator.update(listing: listing, running: []); scroll.layoutSubtreeIfNeeded()
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 5000)); scroll.reflectScrolledClipView(scroll.contentView)
        let position = scroll.contentView.bounds.minY
        let reloads = table.reloads
        for index in 0..<200 { coordinator.update(listing: listing, running: index.isMultiple(of: 2) ? [apps[76].path] : []) }
        scroll.layoutSubtreeIfNeeded()
        #expect(table.numberOfRows == 10_000)
        #expect(table.reloads == reloads)
        #expect(scroll.contentView.bounds.minY == position)
        let cells = AppLibraryFixture.views(table).compactMap { $0 as? InstalledAppListCell }
        #expect(!cells.isEmpty && cells.count < 30)
        #expect(cells.allSatisfy { cell in !AppLibraryFixture.views(cell).contains { String(describing: type(of: $0)).contains("NSHostingView") } })
        print("APP_LIBRARY_SCALE rows=\(table.numberOfRows) cells=\(cells.count) statusUpdates=200 fullReloadsDuringStatus=\(table.reloads - reloads) loadAndUpdatesMs=\((ProcessInfo.processInfo.systemUptime - started) * 1000)")
        coordinator.detach()
    }

    @Test func metadataRefreshKeepsTheScrollPositionAndTheSelectedPath() throws {
        let apps = (0..<1000).map { AppLibraryFixture.app($0) }
        let coordinator = InstalledAppsListCoordinator(selection: .constant(apps[700].path))
        let scroll = InstalledAppsList.makeScroll(coordinator: coordinator)
        scroll.frame = CGRect(x: 0, y: 0, width: 330, height: 400); coordinator.table?.frame = scroll.bounds
        coordinator.update(listing: InstalledAppsListing(apps: apps), running: []); scroll.layoutSubtreeIfNeeded()
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 5000)); scroll.reflectScrolledClipView(scroll.contentView)
        let position = scroll.contentView.bounds.minY
        var changed = apps; changed[76] = AppLibraryFixture.app(76, name: "Updated title")
        coordinator.update(listing: InstalledAppsListing(apps: changed), running: []); scroll.layoutSubtreeIfNeeded()
        #expect(scroll.contentView.bounds.minY == position)
        #expect(coordinator.table?.selectedRow == 700)
        coordinator.detach()
    }
}
