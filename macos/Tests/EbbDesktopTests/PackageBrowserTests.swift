import AppKit
import EbbCore
import Testing
@testable import EbbDesktop

@MainActor
struct PackageBrowserTests {
    @Test func searchesAllReturnedPackagesIncludingTheLastEntryVersionsAndProjects() throws {
        let state = PackageBrowserState(); state.replace(try SourcesFixture.inventory(count: 2000))
        #expect(state.listing.count == 2002)
        state.query = "package-1999"; #expect(state.listing.map(\.name) == ["package-1999"])
        state.query = "  2.4.23  "; #expect(state.listing.map(\.id) == ["project:@studio/image-engine"])
        state.query = "Project-19"; #expect(state.listing.map(\.id) == ["project:@studio/image-engine"])
        state.query = ""; #expect(state.listing.count == 2002)
    }
    @Test func projectAndCacheCopiesOfTheSameNameHaveIndependentIdentityAndScope() throws {
        let state = PackageBrowserState(); state.replace(try SourcesFixture.inventory())
        state.query = "@studio/image-engine"
        #expect(Set(state.listing.map(\.id)).count == 2)
        state.scope = .cache; #expect(state.listing.count == 1 && state.selected?.isCache == true)
        #expect(state.selectedProject == nil)
        state.scope = .projects; #expect(state.selected?.copies == 32 && state.selected?.projects.count == 20)
        #expect(state.selected?.versions.count == 24)
    }
    @Test func selectionAndProjectChoiceSurviveSortAndSameInventoryRefresh() throws {
        let state = PackageBrowserState(); let inventory = try SourcesFixture.inventory()
        state.replace(inventory); state.select("project:@studio/image-engine"); state.selectedProject = "/SampleDisk/Projects/Project-19"
        state.position = 400; state.sort = .name
        #expect(state.position == 0 && state.selectedID == "project:@studio/image-engine")
        #expect(state.selectedProject == "/SampleDisk/Projects/Project-19")
        state.replace(inventory); #expect(state.selectedProject == "/SampleDisk/Projects/Project-19")
        state.query = "absent"; #expect(state.selected == nil && state.selectedProject == nil)
        state.query = ""; #expect(state.selected != nil)
    }
    @Test func rootResetClearsSearchSelectionPositionAndCachedInventory() throws {
        let state = PackageBrowserState(); state.replace(try SourcesFixture.inventory()); state.query = "package-2"; state.position = 100
        state.reset(); #expect(state.listing.isEmpty && state.totalCount == 0 && state.query.isEmpty && state.position == 0 && state.selected == nil)
    }
    @Test func nativeListRetainsEveryReturnedRowWithoutCreatingAllItsCells() throws {
        let state = PackageBrowserState(); state.replace(try SourcesFixture.inventory(count: 2000))
        let coordinator = PackageListCoordinator(state: state)
        // Exercise the real view factory with its retained coordinator.
        let view = PackageList.makeScroll(coordinator: coordinator)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 460, height: 480), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view; view.frame = window.contentLayoutRect; coordinator.update(); window.layoutIfNeeded(); view.layoutSubtreeIfNeeded()
        defer { coordinator.detach(); window.contentView = nil }
        let table = try #require(coordinator.table)
        #expect(table.numberOfRows == 2002)
        #expect(SourcesFixture.views(table).compactMap { $0 as? PackageListCell }.count < 30)
        let action = try #require(coordinator.action(row: 0)); #expect(coordinator.entry(for: action)?.copies == 32)
        state.query = "package-1999"; coordinator.update(); #expect(table.numberOfRows == 1 && coordinator.entry(for: action) == nil)
        coordinator.setInteractive(false); #expect(coordinator.action(row: 0) == nil)
        coordinator.detach(); #expect(coordinator.table == nil && table.delegate == nil && table.dataSource == nil && table.contextMenuProvider == nil)
    }
    @Test func nativeMenuUsesItsRepresentedPathAndRetiresOnPackageChangeOrDisable() throws {
        let state = PackageBrowserState(); state.replace(try SourcesFixture.inventory())
        let coordinator = PackageLocationsCoordinator(state: state)
        let scroll = PackageLocationsList.makeScroll(coordinator: coordinator); coordinator.update()
        var copied: String?, opened: String?, revealed: String?
        coordinator.copy = { copied = $0 }; coordinator.open = { opened = $0 }; coordinator.reveal = { revealed = $0 }
        let menu = try #require(coordinator.menu(row: 19))
        state.selectedProject = state.selected?.projects.first; coordinator.update()
        for item in menu.items { _ = item.target?.perform(item.action, with: item) }
        #expect(copied == "/SampleDisk/Projects/Project-19" && opened == copied && revealed == copied)
        copied = nil; coordinator.setInteractive(false)
        let copyItem = try #require(menu.items.last); _ = copyItem.target?.perform(copyItem.action, with: copyItem)
        #expect(copied == nil)
        coordinator.setInteractive(true); let action = try #require(coordinator.action(row: 0))
        state.scope = .cache; coordinator.update(); #expect(coordinator.location(for: action) == nil)
        let table = try #require(coordinator.table); coordinator.detach()
        #expect(table.target == nil && table.delegate == nil && table.keyHandler == nil && table.contextMenuProvider == nil)
        withExtendedLifetime(scroll) {}
    }
    @Test func detachingLocationListReleasesCapturedActionOwnersWhileViewLives() throws {
        var owner: NSObject? = NSObject(); weak let released = owner
        let state = PackageBrowserState(); state.replace(try SourcesFixture.inventory())
        let coordinator = PackageLocationsCoordinator(state: state), view = PackageLocationsList.makeScroll(coordinator: coordinator)
        coordinator.open = { [captured = owner!] _ in _ = captured }; owner = nil
        #expect(released != nil); coordinator.detach(); #expect(released == nil)
        withExtendedLifetime(view) {}
    }
    @Test func inventoryReorderKeepsTheTopPackageAndItsOffsetInsteadOfJumping() throws {
        let state = PackageBrowserState(); state.replace(try SourcesFixture.inventory())
        let coordinator = PackageListCoordinator(state: state)
        let scroll = PackageList.makeScroll(coordinator: coordinator)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 460, height: 130), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = scroll; scroll.frame = window.contentLayoutRect
        defer { coordinator.detach(); window.contentView = nil }
        coordinator.update(); window.layoutIfNeeded(); scroll.layoutSubtreeIfNeeded()
        scroll.restore(to: 75); scroll.layoutSubtreeIfNeeded()
        let original = try #require(coordinator.action(row: 1)), before = scroll.retainedPosition
        state.replace(try SourcesFixture.inventory(cachedLargest: true)); coordinator.update(); scroll.layoutSubtreeIfNeeded()
        let moved = try #require(coordinator.action(row: 2))
        #expect(original.id == moved.id)
        #expect(abs(scroll.retainedPosition - before - 64) < 1)
        #expect(state.selectedID == "project:@studio/image-engine")
    }

}
