import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class QuickActionsCoordinatorTests: XCTestCase {
    func testSearchOpensOnlyAfterDismissalInTheOriginatingWindow() throws {
        let store = EbbStore(), window = QuickActionTestWindow(), popover = ReviewTestPopover()
        let coordinator = QuickActionsCoordinator(store: store, popover: popover)
        defer { coordinator.detach(); window.contentView = nil }
        let button = NSButton(); window.contentView = button
        coordinator.toggle(button)
        let panel = try XCTUnwrap(popover.contentViewController as? NSHostingController<QuickActionsPanel>).rootView
        panel.choose(.search)
        XCTAssertFalse(store.showCommands)
        XCTAssertNil(store.commandSearchOwner)
        popover.finishClosing()
        XCTAssertTrue(store.showCommands)
        XCTAssertTrue(store.commandSearchOwner === window)
        store.showCommands = false; store.commandSearchOwner = nil
        coordinator.popoverDidClose(Notification(name: NSPopover.didCloseNotification, object: popover))
        XCTAssertFalse(store.showCommands)
        XCTAssertNil(store.commandSearchOwner)
    }

    func testSelectionWaitsForDismissalAndRunsOnlyOnce() throws {
        let store = EbbStore(), window = QuickActionTestWindow(), popover = ReviewTestPopover()
        let coordinator = QuickActionsCoordinator(store: store, popover: popover)
        defer { coordinator.detach(); window.contentView = nil }
        let button = NSButton(); window.contentView = button
        coordinator.toggle(button)
        let panel = try XCTUnwrap(popover.contentViewController as? NSHostingController<QuickActionsPanel>).rootView
        let initial = store.section
        panel.choose(.task(.apps))
        panel.choose(.task(.duplicates))
        XCTAssertEqual(store.section, initial, "Navigation waits for native dismissal, and another click cannot replace the pending choice")
        popover.finishClosing()
        XCTAssertEqual(store.section, .apps)
        store.section = .duplicates
        coordinator.popoverDidClose(Notification(name: NSPopover.didCloseNotification, object: popover))
        XCTAssertEqual(store.section, .duplicates, "A duplicate close callback must not replay the action")
    }

    func testRetiredWindowCannotOpenASheetAfterDismissal() throws {
        let store = EbbStore(), window = QuickActionTestWindow(), popover = ReviewTestPopover()
        let coordinator = QuickActionsCoordinator(store: store, popover: popover)
        defer { coordinator.detach(); window.contentView = nil }
        let button = NSButton(); window.contentView = button
        coordinator.toggle(button)
        let panel = try XCTUnwrap(popover.contentViewController as? NSHostingController<QuickActionsPanel>).rootView
        panel.choose(.help)
        XCTAssertFalse(store.showHelp)
        window.fixtureVisible = false
        popover.finishClosing()
        XCTAssertFalse(store.showHelp)
    }

    func testDetachedCoordinatorRejectsRetainedPanelActions() throws {
        let store = EbbStore(), window = QuickActionTestWindow(), popover = ReviewTestPopover()
        let coordinator = QuickActionsCoordinator(store: store, popover: popover)
        defer { window.contentView = nil }
        let button = NSButton(); window.contentView = button
        coordinator.toggle(button)
        let panel = try XCTUnwrap(popover.contentViewController as? NSHostingController<QuickActionsPanel>).rootView
        panel.choose(.help)
        coordinator.detach()
        panel.choose(.help)
        popover.finishClosing()
        XCTAssertFalse(store.showHelp)
        XCTAssertNil(popover.contentViewController)
    }
}
