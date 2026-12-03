import AppKit
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class BrewPackageNavigationTests: XCTestCase {
    func testSelectingDistantPackagesInBothBrowsers() async throws {
        let inventory = try AppUpdateFixture.inventory(count: 2_000)
        let catalog = AppUpdateFixture.catalog(inventory)
        let apps = AppUpdatesState(catalog: catalog)
        await catalog.read()
        catalog.filter = .all
        apps.filter = .managed
        try exercise(catalog)
        try exercise(apps)
    }

    func testRefreshingAnInventoryRetiresSharedAndRemovedAppLinks() async throws {
        let path = "/owned/Apps/Studio-0.app"
        let sharedArtifacts = ["artifacts": [["app": ["Studio.app"], "target": path]]]
        var next = try AppUpdateFixture.inventory(count: 160)
        let catalog = BrewState(read: { next }, prepare: { _ in throw BrewError.unsupportedPackage }, perform: { _ in next })
        let apps = AppUpdatesState(catalog: catalog)
        await catalog.read()
        XCTAssertEqual(apps.package(at: path)?.token, "studio-0")

        next = try AppUpdateFixture.inventory(count: 160, metadata: [10: sharedArtifacts, 20: sharedArtifacts])
        await catalog.read()
        XCTAssertNil(apps.package(at: path))

        next = try AppUpdateFixture.inventory(count: 160, updated: [20], removed: [0], metadata: [20: sharedArtifacts])
        await catalog.read()
        XCTAssertNil(apps.installedPackage("cask:studio-0"))
        let current = try XCTUnwrap(apps.package(at: path))
        XCTAssertEqual(current.token, "studio-20")
        XCTAssertEqual(current.installed, ["2.0.0"])
        XCTAssertNil(apps.package(at: "/owned/Apps/Studio-20.app"))
    }

    private func exercise<State: ObservableObject & BrewPackageListing>(_ state: State) throws {
        let (host, window) = AppLibraryFixture.mount(BrewPackageList(state: state), size: CGSize(width: 345, height: 380))
        defer { window.contentView = nil }
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
        let coordinator = try XCTUnwrap(table.delegate as? BrewPackageListCoordinator)
        let last = state.listing.count - 1
        XCTAssertEqual(table.numberOfRows, state.listing.count)
        var peakRows = 0
        for row in [last, 0, last - 1, 1, last - 2, 2, last - 3, 3] {
            let package = state.listing[row]
            state.selectedID = package.id
            coordinator.update()
            coordinator.revealSelection(request: UUID())
            host.layoutSubtreeIfNeeded()
            XCTAssertTrue(table.visibleRect.intersects(table.rect(ofRow: row)))
            var realizedRows = 0
            table.enumerateAvailableRowViews { _, _ in realizedRows += 1 }
            XCTAssertGreaterThan(realizedRows, 0)
            let viewportRows = table.rows(in: table.visibleRect).length
            XCTAssertLessThanOrEqual(realizedRows, viewportRows + 8)
            peakRows = max(peakRows, realizedRows)
            let selection = state.selected
            XCTAssertEqual(selection, package)
            XCTAssertEqual(table.selectedRow, row)
        }
        print("Brew navigation: \(table.numberOfRows) records, peak \(peakRows) realized rows")
    }
}
