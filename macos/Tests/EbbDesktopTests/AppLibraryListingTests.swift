import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct AppLibraryListingTests {
    @Test func selectionModesAndRemovalChoicesReuseTheExistingOrderedResult() throws {
        let suite = "ebb.app-listing-test.\(UUID().uuidString)", preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let state = InstalledAppsState(preferences: preferences), store = EbbStore(appsState: state)
        let apps = (0..<2000).map { AppLibraryFixture.app($0) }
        store.apps = apps
        let original = state.listing
        for index in 0..<200 {
            state.selectedPath = apps[index].path
            state.page = index.isMultiple(of: 2) ? .library : .updates
            state.choosingApplication = index.isMultiple(of: 2)
            state.rememberRemovalChoice([], for: apps[index].path)
            #expect(state.listing === original)
        }
        store.apps = apps
        state.filter = state.filter; state.sort = state.sort
        #expect(state.listing === original)
        #expect(state.selectedPath == apps[199].path)
    }

    @Test func everySortAndSearchKeepsTheExistingMeaningAndChosenApp() throws {
        let suite = "ebb.app-order-test.\(UUID().uuidString)", preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let state = InstalledAppsState(preferences: preferences)
        let a = InstalledApp(name: "Studio 10", bundleId: "com.example.archive", path: "/Apps/A.app", bytes: 90, alloc: 90, apple: false, rootOwned: false, executable: "A", leftoverBytes: 10)
        let b = InstalledApp(name: "Studio 2", bundleId: "com.example.browser", path: "/Apps/B.app", bytes: 20, alloc: 20, apple: false, rootOwned: false, executable: "B", leftoverBytes: 50)
        state.replaceInventory([b, a]); state.selectedPath = a.path
        #expect(state.listing.paths == [a.path, b.path])
        state.sort = "name"; #expect(state.listing.paths == [b.path, a.path])
        state.sort = "library"; #expect(state.listing.paths == [b.path, a.path])
        state.filter = "BROWSER"; #expect(state.listing.paths == [b.path])
        #expect(state.selectedPath == a.path)
        state.filter = "no matching app"; #expect(state.listing.apps.isEmpty)
        state.filter = ""; #expect(state.listing.app(at: state.selectedPath) == a)
        state.filter = "Studio 10"; #expect(state.listing.paths == [a.path])
    }

    @Test func refreshedMetadataRebuildsTheResultWithoutDiscardingKeptFileChoices() throws {
        let suite = "ebb.app-refresh-test.\(UUID().uuidString)", preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let state = InstalledAppsState(preferences: preferences), app = AppLibraryFixture.app(0)
        state.replaceInventory([app]); state.rememberRemovalChoice([], for: app.path)
        weak let retired = state.listing
        let changed = InstalledApp(name: "Updated name", bundleId: app.bundleId, version: "2.0.0", path: app.path, bytes: 77, alloc: 77, apple: false, rootOwned: false, executable: app.executable, leftovers: app.leftovers, leftoverBytes: app.leftoverBytes)
        state.replaceInventory([changed])
        #expect(retired == nil)
        #expect(state.listing.app(at: app.path)?.version == "2.0.0")
        #expect(state.listing.app(at: app.path)?.bytes == 77)
        #expect(state.selectedPath == app.path && state.removalChoice(for: app.path) == [])
        state.replaceInventory([])
        #expect(state.selectedPath == nil && state.removalChoice(for: app.path) == nil)
        state.replaceInventory([changed])
        #expect(state.removalChoice(for: app.path) == nil)
    }

    @Test func duplicatePathsKeepTheFirstReportedRowWithoutTrapping() {
        let app = AppLibraryFixture.app(0)
        let listing = InstalledAppsListing(apps: [app, app])
        #expect(listing.apps.count == 2 && listing.row(for: app.path) == 0)
        #expect(listing.row(for: nil) == nil && listing.row(for: "/missing") == nil)
    }

    @Test func nativeTableReusesTheSnapshotForStatusUpdatesAndReleasesItOnDetach() throws {
        let apps = (0..<1000).map { AppLibraryFixture.app($0) }
        let table = AppListReloadRecorder(), coordinator = InstalledAppsListCoordinator(selection: .constant(apps[700].path))
        let scroll = InstalledAppsList.makeScroll(coordinator: coordinator, table: table)
        scroll.frame = CGRect(x: 0, y: 0, width: 330, height: 400); table.frame = scroll.bounds
        weak var retired: InstalledAppsListing?
        autoreleasepool {
            let listing = InstalledAppsListing(apps: apps); retired = listing
            coordinator.update(listing: listing, running: []); scroll.layoutSubtreeIfNeeded()
            scroll.contentView.scroll(to: CGPoint(x: 0, y: 5000)); scroll.reflectScrolledClipView(scroll.contentView)
            let position = scroll.contentView.bounds.minY, reloads = table.reloads
            for index in 0..<200 { coordinator.update(listing: listing, running: index.isMultiple(of: 2) ? [apps[700].path] : []) }
            #expect(table.reloads == reloads && scroll.contentView.bounds.minY == position)
        }
        #expect(retired != nil)
        coordinator.detach()
        #expect(retired == nil && table.delegate == nil && table.dataSource == nil)
    }

    @Test func warmResultMeasurementsCompareRepeatedOrderingWithCachedNavigation() throws {
        let suite = "ebb.app-listing-benchmark.\(UUID().uuidString)", preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let state = InstalledAppsState(preferences: preferences)
        let apps = (0..<2000).map { AppLibraryFixture.app($0, name: "Studio \(2000 - $0)") }
        state.sort = "name"
        let buildStart = ProcessInfo.processInfo.systemUptime
        state.replaceInventory(apps)
        let buildMs = (ProcessInfo.processInfo.systemUptime - buildStart) * 1000
        let listing = state.listing, expected = listing.paths
        var baseline: [Double] = [], cached: [Double] = [], checksum = 0
        for _ in 0..<7 {
            let oldStart = ProcessInfo.processInfo.systemUptime
            for index in 0..<20 {
                let ordered = InstalledAppsOrdering.visible(apps, filter: "", sort: "name")
                checksum += ordered.firstIndex { $0.path == expected[index] } ?? 0
            }
            baseline.append((ProcessInfo.processInfo.systemUptime - oldStart) * 1000)
            let newStart = ProcessInfo.processInfo.systemUptime
            for index in 0..<20 {
                state.selectedPath = expected[index]
                checksum += state.listing.row(for: state.selectedPath) ?? 0
            }
            cached.append((ProcessInfo.processInfo.systemUptime - newStart) * 1000)
        }
        #expect(checksum == 2660 && state.listing === listing)
        #expect(listing.paths == InstalledAppsOrdering.visible(apps, filter: "", sort: "name").map(\.path))
        print("APP_LIBRARY_ORDERING_BENCHMARK apps=2000 updatesPerRun=20 runs=7 buildMs=\(buildMs) baselineMs=\(baseline) cachedNavigationMs=\(cached) checksum=\(checksum)")
    }
}
