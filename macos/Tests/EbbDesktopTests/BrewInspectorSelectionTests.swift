import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
final class BrewInspectorSelectionTests: XCTestCase {
    func testOperationLinkFollowsTheReviewedPackageWithoutChangingTheFilter() async throws {
        let inventory = try BrewFixture.inventory(count: 8, long: true)
        let updated = try BrewFixture.inventory(count: 8, long: true, firstVersions: ["2.0.0"])
        let gate = ReviewResponseGate(endpoint: "apply")
        let state = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) },
                              performWithProgress: { _, progress in
            await progress(.applying)
            await gate.pause("apply")
            return updated
        })
        let store = BrewFixture.store(state)
        store.section = .settings
        let size = CGSize(width: 1050, height: 740)
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store), size: size)
        defer { window.contentView = nil }
        await state.read()
        let package = try XCTUnwrap(state.listing.first { $0.token == "studio/tools/tool-0" })
        let other = try XCTUnwrap(state.listing.first { $0.id != package.id })
        await state.prepare(package)
        let review = try XCTUnwrap(state.review)
        let task = Task { await state.perform(review) }
        await gate.waitUntilHeld()
        host.layoutSubtreeIfNeeded()
        let footer = CGRect(x: 0, y: host.isFlipped ? size.height - 36 : 0, width: size.width, height: 36)
        XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["Updating"], region: footer)["Updating"])

        state.selectedID = other.id
        state.showOperationPackage(other.id)
        XCTAssertEqual(state.selected?.id, other.id)
        XCTAssertNil(state.takeOperationRevealRequest())
        state.showOperationPackage(package.id)
        XCTAssertEqual(state.selected?.id, package.id)
        XCTAssertNotNil(state.takeOperationRevealRequest())
        XCTAssertNil(state.takeOperationRevealRequest(), "A later visit must not replay the scroll")

        state.showOperationPackage(package.id)
        state.selectedID = other.id
        XCTAssertNil(state.takeOperationRevealRequest(), "A selection change cancels the pending reveal")
        await gate.release()
        await task.value
        host.layoutSubtreeIfNeeded()
        XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["Updated"], region: footer)["Updated"])

        state.showOperationPackage(package.id)
        XCTAssertEqual(state.selected?.id, package.id)
        XCTAssertEqual(state.selected?.installed, ["2.0.0"])
        XCTAssertTrue(state.selectedOutsideResults)
        XCTAssertEqual(state.filter, .updates)
        XCTAssertFalse(state.listing.contains { $0.id == package.id })
        XCTAssertNil(state.takeOperationRevealRequest(), "A filtered package must not scroll the list")
    }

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
