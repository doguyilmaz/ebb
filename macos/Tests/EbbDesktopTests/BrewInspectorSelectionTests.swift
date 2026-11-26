import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
final class BrewInspectorSelectionTests: XCTestCase {
    func testExplicitPackageRevealScrollsToAnOffscreenRowOnlyOnce() async throws {
        let state = BrewFixture.state(try BrewFixture.inventory(count: 80))
        await state.read()
        let coordinator = BrewPackageListCoordinator(state: state)
        let scroll = NativeFileScrollView(frame: CGRect(x: 0, y: 0, width: 345, height: 310))
        let table = NativeFileTableView()
        table.rowHeight = 76
        table.intercellSpacing = .zero
        table.addTableColumn(NSTableColumn(identifier: .init("brew")))
        table.dataSource = coordinator
        table.delegate = coordinator
        scroll.documentView = table
        coordinator.table = table
        coordinator.scroll = scroll
        defer { coordinator.detach() }

        coordinator.update()
        scroll.layoutSubtreeIfNeeded()
        let target = state.listing.count - 1
        state.selectedID = state.listing[target].id
        let start = scroll.documentVisibleRect
        coordinator.update()
        XCTAssertEqual(scroll.documentVisibleRect, start, "Changing the inspector alone keeps the list still")
        XCTAssertFalse(start.intersects(table.rect(ofRow: target)))

        let reveal = UUID()
        coordinator.revealSelection(request: reveal)
        XCTAssertTrue(scroll.documentVisibleRect.intersects(table.rect(ofRow: target)))
        XCTAssertEqual(table.selectedRow, target)

        table.scrollRowToVisible(0)
        coordinator.revealSelection(request: reveal)
        XCTAssertFalse(scroll.documentVisibleRect.intersects(table.rect(ofRow: target)), "Subsequent layout must not pull the list back")
    }

    func testNewPackageStartsAtTopWhileSamePackageRefreshKeepsReadingPosition() async throws {
        let inventory = try BrewFixture.inventory(count: 2, long: true)
        let state = BrewFixture.state(inventory)
        let store = BrewFixture.store(state)
        await state.read()
        state.filter = .all
        let packages = inventory.packages.filter { $0.kind == .formula }
        state.selectedID = packages[0].id
        let (host, window) = AppLibraryFixture.mount(BrewView(store: store), size: CGSize(width: 900, height: 550))
        defer { window.contentView = nil }
        func inspectorScroll() throws -> NSScrollView {
            try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }
                .first { !($0 is NativeFileScrollView) })
        }
        let scroll = try inspectorScroll()
        let document = try XCTUnwrap(scroll.documentView)
        let originalFrame = scroll.convert(scroll.bounds, to: host)
        let bottom = document.bounds.height - scroll.contentSize.height
        XCTAssertGreaterThan(bottom, 50, "The fixture must actually need scrolling")
        scroll.contentView.scroll(to: CGPoint(x: 0, y: bottom))
        scroll.reflectScrolledClipView(scroll.contentView)
        let position = scroll.contentView.bounds.origin.y
        XCTAssertGreaterThan(position, 50)

        await state.read()
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(try inspectorScroll() === scroll, "Refreshing the selected package must preserve the reading surface")
        XCTAssertEqual(scroll.contentView.bounds.origin.y, position, accuracy: 1)

        state.selectedID = packages[1].id
        host.layoutSubtreeIfNeeded()
        let next = try inspectorScroll()
        XCTAssertEqual(next.contentView.bounds.origin.y, 0, accuracy: 1, "A different package must show its name and versions first")
        XCTAssertEqual(next.convert(next.bounds, to: host), originalFrame, "Selection must not resize the inspector")
    }
}
