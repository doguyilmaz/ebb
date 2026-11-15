import AppKit
import EbbCore
import EbbRuntime
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct AppUpdatesTests {
    @Test func declaredAppUpdatesIncludeOwnUpdatersAndLeaveFontsInThePackageWorkspace() async throws {
        let catalog = AppUpdateFixture.catalog(try AppUpdateFixture.inventory()), state = AppUpdatesState(catalog: catalog)
        #expect(!state.hasInventory && state.listing.isEmpty)
        await catalog.read()
        #expect(state.hasInventory && state.packages.count == 30 && state.reportedCount == 10 && state.listing.count == 10)
        #expect(state.listing.first?.selfUpdating == true)
        #expect(!state.packages.contains { $0.token == "owned-font" })
    }
    @Test func appAndPackageBrowsersKeepIndependentQueriesSelectionsAndReadingPositions() async throws {
        let catalog = AppUpdateFixture.catalog(try AppUpdateFixture.inventory(count: 2000)), state = AppUpdatesState(catalog: catalog)
        await catalog.read(); catalog.filter = .all; catalog.query = "studio-3"; let selected = catalog.selectedID; catalog.position = 76
        state.filter = .managed; state.query = "  studio-1999  "; #expect(state.selected?.token == "studio-1999")
        #expect(catalog.query == "studio-3" && catalog.selectedID == selected && catalog.position == 76)
        state.query = "1.1.0"; #expect(state.listing.count == 2000)
        state.query = ""; state.selectedID = "cask:studio-25"; state.position = 1900
        await catalog.read(); #expect(state.selectedID == "cask:studio-25" && state.position == 1900)
        state.query = "not-found"; #expect(state.position == 0 && state.selected == nil)
    }
    @Test func libraryLinksRequireOneExplicitNormalizedPathAndNeverGuessByAppName() async throws {
        let catalog = AppUpdateFixture.catalog(try AppUpdateFixture.inventory()), state = AppUpdatesState(catalog: catalog); await catalog.read()
        #expect(state.package(at: "/owned/Apps/./Studio-0.app")?.token == "studio-0")
        #expect(state.package(at: "/owned/Downloads/Studio-0.app") == nil)
        #expect(state.package(at: "/owned/Apps/Studio-0.app.backup") == nil)
        let duplicate = AppUpdateFixture.catalog(try AppUpdateFixture.inventory(duplicate: true)), ambiguous = AppUpdatesState(catalog: duplicate); await duplicate.read()
        #expect(ambiguous.package(at: "/owned/Apps/Studio-0.app") == nil)
    }
    @Test func updatesPageDoesNotFetchTheScannedLibraryAndIntakeReturnsToTheLibrary() async throws {
        let store = EbbStore(); store.showAppsPage(.updates)
        await store.load(force: true)
        #expect(!store.loading && !store.pages.loadedSections.contains(.apps) && store.pages.task == nil)
        let app = AppLibraryFixture.app(0, name: "Owned app"); store.apps = [app]; store.pages.loadedSections.insert(.apps)
        store.appsState.rememberRemovalChoice([app.path], for: app.path)
        store.openApplication(URL(fileURLWithPath: app.path))
        #expect(store.section == .apps && store.appsState.page == .library && store.appsState.selectedPath == app.path)
        #expect(store.appsState.removalChoice(for: app.path) == [app.path])
    }
    @Test func paletteAndLibraryReviewUseTheSameOwnedUpdaterAndRetireOnNavigation() async throws {
        let catalog = AppUpdateFixture.catalog(try AppUpdateFixture.inventory()), store = BrewFixture.store(catalog)
        await catalog.read(); let package = try #require(store.appUpdates.packages.first { $0.canUpgrade })
        PaletteDestination.appUpdates.perform(in: store)
        #expect(store.section == .apps && store.appsState.page == .updates)
        await store.reviewAppUpdate(package)
        #expect(catalog.review?.package?.id == package.id && store.appUpdates.selected?.id == package.id)
        store.section = .homebrew; #expect(catalog.review == nil)
    }
    @Test func libraryTableAndItsReadingPositionSurviveSwitchingToUpdatesAndBack() throws {
        let suite = "ebb.apps-tab-layout-" + UUID().uuidString, preferences = try #require(UserDefaults(suiteName: suite)); defer { preferences.removePersistentDomain(forName: suite) }
        let state = InstalledAppsState(preferences: preferences); state.filter = ""; state.sort = "name"
        let store = EbbStore(appsState: state); store.apps = (0..<100).map { AppLibraryFixture.app($0, name: String(format: "App %03d", $0)) }
        let activity = AppActivity(runningPaths: [])
        let host = NSHostingView(rootView: InstalledAppsView(store: store, activity: activity).frame(width: 1112, height: 704))
        host.frame = CGRect(x: 0, y: 0, width: 1112, height: 704)
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.contentView = host; defer { window.contentView = nil }
        window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
        let table = try #require(SourcesFixture.views(host).compactMap { $0 as? NSTableView }.first { $0.tableColumns.first?.identifier.rawValue == "app" })
        let scroll = try #require(table.enclosingScrollView as? NativeFileScrollView); scroll.restore(to: 640); scroll.layoutSubtreeIfNeeded(); let position = scroll.retainedPosition
        store.showAppsPage(.updates); host.rootView = InstalledAppsView(store: store, activity: activity).frame(width: 1112, height: 704); host.layoutSubtreeIfNeeded()
        #expect(table.dataSource != nil && !table.isEnabled)
        store.showAppsPage(.library); host.rootView = InstalledAppsView(store: store, activity: activity).frame(width: 1112, height: 704); host.layoutSubtreeIfNeeded()
        let restored = SourcesFixture.views(host).compactMap { $0 as? NSTableView }.first { $0.tableColumns.first?.identifier.rawValue == "app" }
        #expect(restored === table && table.isEnabled && abs(scroll.retainedPosition - position) < 1)
    }
    @Test func updateStateAndCatalogSubscriptionsDoNotRetainEachOther() throws {
        var catalog: BrewState? = AppUpdateFixture.catalog(try AppUpdateFixture.inventory())
        var state: AppUpdatesState? = AppUpdatesState(catalog: try #require(catalog))
        weak let retainedState = state, retainedCatalog = catalog
        state = nil; catalog = nil
        #expect(retainedState == nil && retainedCatalog == nil)
    }
    @Test func reconnectRetiresTheSharedUpdateReviewBeforeOpeningAnotherConnection() async throws {
        let catalog = AppUpdateFixture.catalog(try AppUpdateFixture.inventory())
        let store = EbbStore(brewState: catalog, connectionProvider: { throw URLError(.cannotConnectToHost) })
        store.showAppsPage(.updates); await catalog.prepare(nil); #expect(catalog.review != nil)
        await store.reconnect()
        #expect(catalog.review == nil)
        if case .failed = store.connection {} else { Issue.record("Owned connection fixture must fail") }
    }
}
