import AppKit
import EbbCore
@testable import EbbRuntime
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
    @Test func aVerifiedUpdateKeepsTheExactInspectedAppOutsideTheActiveResults() async throws {
        let before = try AppUpdateFixture.inventory(count: 12)
        let after = try AppUpdateFixture.inventory(count: 12, updated: [3])
        let catalog = BrewState(read: { before }, prepare: { BrewReview(executable: before.executable, package: $0) }, perform: { _ in after })
        let state = AppUpdatesState(catalog: catalog)
        await catalog.read()
        let target = try #require(state.listing.first { $0.token == "studio-3" })
        state.query = "studio-3"
        state.selectedID = target.id
        let context = state.listContext
        await catalog.prepare(target)
        await catalog.perform(try #require(catalog.review))

        #expect(state.filter == .updates && state.query == "studio-3" && state.listContext == context)
        #expect(state.listing.isEmpty)
        #expect(state.selected?.id == target.id && state.selected?.installed == ["2.0.0"])
        #expect(state.selectedOutsideResults)
        #expect(catalog.resultConfirmed == true)
        state.show(target.id)
        #expect(state.filter == .managed && state.query.isEmpty && !state.selectedOutsideResults)
        #expect(state.listing.contains { $0.id == target.id && $0.installed == ["2.0.0"] })
    }
    @Test func aDifferentHomebrewInstallationRetiresTheSameAppIdentifierAndListPosition() async throws {
        let first = try AppUpdateFixture.inventory(count: 12, executable: BrewInstallation.appleSilicon.executable)
        let second = try AppUpdateFixture.inventory(count: 12, updated: [3], executable: BrewInstallation.intel.executable)
        var installation = BrewInstallation.appleSilicon
        let catalog = BrewState(read: { installation == .appleSilicon ? first : second },
                                prepare: { BrewReview(executable: installation.executable, package: $0) },
                                performWithProgress: { _, _ in first }, discover: { BrewInstallation.allCases },
                                choose: { installation = $0 })
        let state = AppUpdatesState(catalog: catalog)
        await catalog.read()
        state.filter = .managed
        state.selectedID = "cask:studio-3"
        state.position = 380
        let context = state.listContext
        await catalog.switchInstallation(.intel)
        #expect(state.listContext != context && state.position == 0)
        #expect(state.selected?.token == "studio-0")
    }

    @Test func retainedReviewActionCannotFollowAnIdenticalPackageToAnotherInstallation() async throws {
        let arm = BrewInstallation.appleSilicon, intel = BrewInstallation.intel
        let first = try AppUpdateFixture.inventory(count: 12, executable: arm.executable)
        let second = try AppUpdateFixture.inventory(count: 12, executable: intel.executable)
        var installation = arm
        var preparations = 0
        let catalog = BrewState(read: { installation == arm ? first : second }, prepare: { package in
            preparations += 1
            return BrewReview(executable: installation.executable, package: package)
        }, performWithProgress: { _, _ in second }, discover: { BrewInstallation.allCases }, choose: { installation = $0 })
        let store = BrewFixture.store(catalog)
        store.showAppsPage(.library)
        await catalog.read()
        let app = try #require(store.appUpdates.packages.first { $0.canUpgrade })
        await catalog.switchInstallation(intel)
        #expect(store.appUpdates.installedPackage(app.id) == app)
        await store.reviewAppUpdate(app, from: arm.executable)
        #expect(preparations == 0 && catalog.review == nil && store.appsState.page == .library)
        await store.reviewAppUpdate(app, from: intel.executable)
        #expect(preparations == 1 && catalog.review?.executable == intel.executable && store.appsState.page == .updates)
    }

    @Test func removedAppResultSurvivesOtherPackageWorkAndNeverFollowsASameNamedAppAcrossInstallations() async throws {
        let arm = BrewInstallation.appleSilicon
        let intel = BrewInstallation.intel
        let original = try AppUpdateFixture.inventory(count: 6, executable: arm.executable)
        let removed = try AppUpdateFixture.inventory(count: 6, removed: [3], executable: arm.executable)
        let other = try AppUpdateFixture.inventory(count: 6, executable: intel.executable)
        var installation = arm
        var armInventory = original
        let catalog = BrewState(read: { installation == arm ? armInventory : other },
            prepare: { BrewReview(executable: installation.executable, package: $0) }, performWithProgress: { review, _ in
                if case .remove = review.action { armInventory = removed }
                return armInventory
            }, manage: { _, package in
                BrewReview(executable: installation.executable, action: .remove(package, .ready(preview: "Owned removal fixture")))
            }, discover: { BrewInstallation.allCases }, choose: { installation = $0 })
        let store = BrewFixture.store(catalog)
        store.showAppsPage(.updates)
        await catalog.read()
        let app = try #require(store.appUpdates.installedPackage("cask:studio-3"))
        await catalog.prepare(.remove, for: app)
        await catalog.perform(try #require(catalog.review))
        let result = try #require(catalog.lastAppPackageChange)
        #expect(result.title.contains("removed") && !result.needsAttention)

        let font = try #require(catalog.installedPackage("cask:owned-font"))
        await catalog.prepare(font)
        await catalog.perform(try #require(catalog.review))
        await catalog.read()
        #expect(catalog.lastPackageChange?.package.id == font.id)
        #expect(catalog.lastAppPackageChange == result && catalog.operationPackage == nil)
        store.showAppPackageChange(result)
        #expect(store.section == .homebrew && catalog.selected?.id == app.id)
        #expect(catalog.installedPackage(app.id) == nil)
        let (host, window) = AppLibraryFixture.mount(BrewView(store: store), size: CGSize(width: 900, height: 704))
        defer { window.contentView = nil }
        let labels = ["Earlier package record", "Previously recorded version"]
        let inspector = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { #expect(inspector[label] != nil) }
        let footerHeight: CGFloat = 140
        let footerY = host.isFlipped ? host.bounds.height - footerHeight : 0
        let footer = CGRect(x: 372, y: footerY, width: host.bounds.width - 372, height: footerHeight)
        let actions = try RenderedViewText.frames(in: host, labels: ["Absent from the latest inventory", "Review update"], region: footer)
        #expect(actions["Absent from the latest inventory"] != nil && actions["Review update"] == nil)

        store.showAppsPage(.updates)
        await catalog.switchInstallation(intel)
        #expect(catalog.lastAppPackageChange == nil && store.appUpdates.installedPackage(app.id) != nil)
        store.showAppPackageChange(result)
        #expect(store.section == .apps && store.appUpdates.selected?.id != app.id)
        await catalog.switchInstallation(arm)
        #expect(catalog.lastAppPackageChange == result)
    }

    @Test func aLibraryReviewRejectsAnEarlierPackage() async throws {
        let before = try AppUpdateFixture.inventory(count: 12)
        let after = try AppUpdateFixture.inventory(count: 12, updated: [3])
        var inventory = before
        let catalog = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, perform: { _ in after })
        let store = BrewFixture.store(catalog)
        await catalog.read()
        let earlier = try #require(store.appUpdates.packages.first { $0.token == "studio-3" })
        inventory = after
        await catalog.read()
        await store.reviewAppUpdate(earlier, from: before.executable)
        #expect(catalog.review == nil && store.section == .homebrew)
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
        await store.reviewAppUpdate(package, from: catalog.inventory?.executable ?? "")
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
