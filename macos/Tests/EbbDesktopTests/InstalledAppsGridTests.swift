import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class InstalledAppsGridTests: XCTestCase {
    func testTileKeepsItsVisibleRectTrackingAreaAcrossLayout() throws {
        let tile = AppGridTile()
        tile.updateTrackingAreas()
        let area = try XCTUnwrap(tile.trackingAreas.first { $0.options.contains(.inVisibleRect) })
        tile.setFrameSize(NSSize(width: 160, height: 180))
        tile.updateTrackingAreas()
        let areas = tile.trackingAreas.filter { $0.options.contains(.inVisibleRect) }
        XCTAssertEqual(areas.count, 1)
        XCTAssertTrue(areas.first === area)
    }

    func testSameNamedTilesShowInstallationBeforeChangingSelection() throws {
        let apps = (0..<4).map { AppLibraryFixture.app($0, name: "Harbor Studio") }
        let fixture = AppGridFixture(selection: .constant(apps[0].path))
        defer { fixture.close() }
        fixture.coordinator.update(listing: InstalledAppsListing(apps: apps), running: [], context: nil, captions: [:])
        fixture.layout()
        let first = try XCTUnwrap((fixture.grid.item(at: IndexPath(item: 0, section: 0)) as? AppGridItem)?.tile)
        let second = try XCTUnwrap((fixture.grid.item(at: IndexPath(item: 1, section: 0)) as? AppGridItem)?.tile)
        XCTAssertEqual(first.detail.stringValue, "App-0.app")
        XCTAssertEqual(second.detail.stringValue, "App-1.app")
        first.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(first.name.frame.maxY, first.detail.frame.minY)
        XCTAssertLessThanOrEqual(first.detail.frame.maxY, first.detailStatus.frame.minY)
        XCTAssertLessThanOrEqual(first.detailStatus.frame.maxY, first.bounds.height)
    }

    func testSelectionUsesPathsAcrossReorderFilterAndAccessibility() throws {
        let apps = (0..<8).map { AppLibraryFixture.app($0, name: "Same title") }
        var selection: String? = apps[1].path
        let fixture = AppGridFixture(selection: Binding(get: { selection }, set: { selection = $0 }))
        defer { fixture.close() }
        fixture.coordinator.update(listing: InstalledAppsListing(apps: apps), running: [], context: nil, captions: [:]); fixture.layout()
        XCTAssertEqual(fixture.grid.selectionIndexPaths, [IndexPath(item: 1, section: 0)])
        let tile = try XCTUnwrap((fixture.grid.item(at: IndexPath(item: 2, section: 0)) as? AppGridItem)?.tile)
        XCTAssertTrue(tile.accessibilityPerformPress())
        XCTAssertEqual(selection, apps[2].path)
        fixture.coordinator.update(listing: InstalledAppsListing(apps: apps.reversed()), running: [], context: UUID(), captions: [:]); fixture.layout()
        XCTAssertEqual(fixture.grid.selectionIndexPaths, [IndexPath(item: 5, section: 0)])
        fixture.coordinator.update(listing: InstalledAppsListing(apps: [apps[0]]), running: [], context: UUID(), captions: [:]); fixture.layout()
        XCTAssertEqual(selection, apps[2].path)
        XCTAssertTrue(fixture.grid.selectionIndexPaths.isEmpty)
    }

    func testSelectedOffscreenAppIsRevealedAfterInitialLayout() throws {
        let apps = (0..<1000).map { AppLibraryFixture.app($0) }
        let fixture = AppGridFixture(selection: .constant(apps[700].path))
        defer { fixture.close() }
        fixture.coordinator.update(listing: InstalledAppsListing(apps: apps), running: [], context: nil, captions: [:]); fixture.layout()
        let frame = try XCTUnwrap(fixture.grid.layoutAttributesForItem(at: IndexPath(item: 700, section: 0))?.frame)
        XCTAssertTrue(fixture.grid.visibleRect.intersects(frame))
        XCTAssertEqual(fixture.grid.selectionIndexPaths, [IndexPath(item: 700, section: 0)])
    }

    func testResizingTheIconViewportReflowsBothColumnsWithTheSelectionIntact() throws {
        let apps = (0..<120).map { AppLibraryFixture.app($0) }
        let fixture = AppGridFixture(selection: .constant(apps[11].path))
        defer { fixture.close() }
        fixture.coordinator.update(listing: InstalledAppsListing(apps: apps), running: [], context: nil, captions: [:])
        for width in [330, 550, 370] {
            fixture.window.setContentSize(NSSize(width: width, height: 400))
            fixture.layout()
            let first = try XCTUnwrap(fixture.grid.layoutAttributesForItem(at: IndexPath(item: 10, section: 0))?.frame)
            let second = try XCTUnwrap(fixture.grid.layoutAttributesForItem(at: IndexPath(item: 11, section: 0))?.frame)
            XCTAssertEqual(first.minY, second.minY)
            XCTAssertEqual(second.minX - first.maxX, 8, accuracy: 1)
            XCTAssertEqual(first.width, CGFloat(width - 38) / 2, accuracy: 1)
            XCTAssertEqual(fixture.grid.selectionIndexPaths, [IndexPath(item: 11, section: 0)])
        }
    }

    func testPassiveInsertRetainsReadingAnchorInsteadOfSelectedApp() throws {
        let apps = (0..<160).map { AppLibraryFixture.app($0) }
        let fixture = AppGridFixture(selection: .constant(apps[0].path))
        defer { fixture.close() }
        fixture.coordinator.update(listing: InstalledAppsListing(apps: apps), running: [], context: nil, captions: [:]); fixture.layout()
        let before = try XCTUnwrap(fixture.grid.layoutAttributesForItem(at: IndexPath(item: 70, section: 0))?.frame)
        fixture.scroll.restore(to: before.minY + 9); fixture.layout()
        let added = [AppLibraryFixture.app(200), AppLibraryFixture.app(201)]
        fixture.coordinator.update(listing: InstalledAppsListing(apps: added + apps), running: [], context: nil, captions: [:]); fixture.layout()
        let after = try XCTUnwrap(fixture.grid.layoutAttributesForItem(at: IndexPath(item: 72, section: 0))?.frame)
        XCTAssertEqual(fixture.scroll.retainedPosition, after.minY + 9, accuracy: 0.5)
        XCTAssertEqual(fixture.grid.selectionIndexPaths, [IndexPath(item: 2, section: 0)])
    }

    func testThousandAppsReuseVisibleItemsAndStatusUpdatesKeepViewsAndScroll() throws {
        let apps = (0..<1000).map { AppLibraryFixture.app($0) }
        let listing = InstalledAppsListing(apps: apps)
        let fixture = AppGridFixture(selection: .constant(apps[0].path))
        defer { fixture.close() }
        let started = ProcessInfo.processInfo.systemUptime
        fixture.coordinator.update(listing: listing, running: [], context: nil, captions: [:]); fixture.layout()
        let index = IndexPath(item: 2, section: 0)
        let item = try XCTUnwrap(fixture.grid.item(at: index) as? AppGridItem)
        let source = item.tile.icon.representedSource
        let firstFrame = try XCTUnwrap(fixture.grid.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame)
        let secondFrame = try XCTUnwrap(fixture.grid.layoutAttributesForItem(at: IndexPath(item: 1, section: 0))?.frame)
        print("APP_GRID_GEOMETRY grid=\(fixture.grid.bounds) clip=\(fixture.scroll.contentView.bounds) contentSize=\(fixture.scroll.contentSize) insets=\(fixture.scroll.contentInsets) first=\(firstFrame) second=\(secondFrame)")
        XCTAssertEqual(firstFrame.minY, secondFrame.minY)
        XCTAssertGreaterThan(secondFrame.minX, firstFrame.maxX)
        let position = fixture.scroll.retainedPosition
        for count in 0..<200 {
            fixture.coordinator.update(listing: listing, running: count.isMultiple(of: 2) ? [apps[2].path] : [], context: nil, captions: [FilePathKey(path: apps[2].path): "Checked just now"])
        }
        fixture.layout()
        XCTAssertTrue(fixture.grid.item(at: index) === item)
        XCTAssertEqual(item.tile.detail.stringValue, "Checked just now")
        XCTAssertEqual(item.tile.icon.representedSource, source)
        XCTAssertEqual(fixture.scroll.retainedPosition, position)
        let cells = AppLibraryFixture.views(fixture.grid).compactMap { $0 as? AppGridTile }
        XCTAssertGreaterThan(cells.count, 0); XCTAssertLessThan(cells.count, 40)
        XCTAssertEqual(fixture.grid.numberOfItems(inSection: 0), 1000)
        print("APP_GRID_SCALE apps=1000 tiles=\(cells.count) updates=200 ms=\((ProcessInfo.processInfo.systemUptime - started) * 1000)")
    }

    func testDisabledReusedAndRetiredCellsCannotSelectTheirOldApp() throws {
        let apps = (0..<8).map { AppLibraryFixture.app($0) }
        var selected: String? = apps[0].path
        let fixture = AppGridFixture(selection: Binding(get: { selected }, set: { selected = $0 }))
        defer { fixture.close() }
        fixture.coordinator.update(listing: InstalledAppsListing(apps: apps), running: [], context: nil, captions: [:]); fixture.layout()
        let tile = try XCTUnwrap((fixture.grid.item(at: IndexPath(item: 2, section: 0)) as? AppGridItem)?.tile)
        let oldAction = try XCTUnwrap(tile.choose)
        fixture.coordinator.setInteractive(false)
        XCTAssertFalse(oldAction()); XCTAssertEqual(selected, apps[0].path)
        fixture.coordinator.setInteractive(true)
        tile.configure(.scanned(apps[4]), running: false, caption: nil)
        XCTAssertFalse(oldAction()); XCTAssertEqual(selected, apps[0].path)
        let grid = fixture.grid
        fixture.coordinator.detach()
        XCTAssertFalse(oldAction()); XCTAssertNil(tile.choose); XCTAssertNil(tile.icon.task)
        XCTAssertNil(grid.delegate); XCTAssertNil(grid.dataSource)
        fixture.coordinator.update(listing: InstalledAppsListing(apps: apps), running: [], context: nil, captions: [:])
        XCTAssertEqual(fixture.coordinator.collectionView(grid, numberOfItemsInSection: 0), 0)
    }

    func testLayoutPreferenceDoesNotReplaceDataSelectionOrRemovalChoices() throws {
        let suite = "ebb.app-grid-state.\(UUID())"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let state = InstalledAppsState(preferences: preferences)
        let apps = [AppLibraryFixture.app(0), AppLibraryFixture.app(1)]
        state.replaceInventory(apps); state.selectedPath = apps[0].path
        state.rememberRemovalChoice([], for: apps[0].path)
        let listing = state.listing, context = state.listContext, readID = state.catalogueReadID
        XCTAssertEqual(state.layout, .list)
        state.layout = .icons
        XCTAssertTrue(state.listing === listing); XCTAssertEqual(state.listContext, context)
        XCTAssertEqual(state.catalogueReadID, readID); XCTAssertEqual(state.selectedPath, apps[0].path)
        XCTAssertEqual(state.removalChoice(for: apps[0].path), [])
        XCTAssertEqual(InstalledAppsState(preferences: preferences).layout, .icons)
    }

    func testRetiringTheCollectionReleasesItsBindingOwnerAndSnapshot() {
        var owner: InstalledAppsState? = InstalledAppsState()
        weak var releasedOwner = owner
        let fixture = AppGridFixture(selection: Binding(get: { [state = owner!] in state.selectedPath }, set: { [state = owner!] in state.selectedPath = $0 }))
        weak var releasedListing: InstalledAppsListing?
        autoreleasepool {
            let listing = InstalledAppsListing(apps: [AppLibraryFixture.app(0)])
            releasedListing = listing
            fixture.coordinator.update(listing: listing, running: [], context: nil, captions: [:]); fixture.layout()
        }
        owner = nil
        XCTAssertNotNil(releasedOwner); XCTAssertNotNil(releasedListing)
        fixture.close()
        XCTAssertNil(releasedOwner); XCTAssertNil(releasedListing)
    }
}
