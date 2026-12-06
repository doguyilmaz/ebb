import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class QuickActionsCoordinatorTests: XCTestCase {
    func testReopenSeedsTheFocusStyleWithoutReplacingTheHostedPanel() throws {
        let store = EbbStore(), window = QuickActionTestWindow(), popover = ReviewTestPopover()
        let coordinator = QuickActionsCoordinator(store: store, popover: popover)
        defer { coordinator.detach(); window.contentView = nil }
        let button = NSButton(); window.contentView = button
        let controller = try XCTUnwrap(popover.contentViewController as? NSHostingController<QuickActionsPanel>)
        let input = controller.rootView.input

        coordinator.toggle(button, inputEvent: .keyUp)
        XCTAssertTrue(input.usesKeyboard, "Keyboard opening shows the first focus outline")
        XCTAssertTrue(input.forwardingWindow === window)
        coordinator.toggle(button, inputEvent: .keyUp)
        popover.finishClosing()
        XCTAssertNil(input.forwardingWindow)

        coordinator.toggle(button, inputEvent: .leftMouseUp)
        XCTAssertFalse(input.usesKeyboard, "Pointer opening discards the earlier keyboard appearance")
        XCTAssertTrue(popover.contentViewController === controller, "Keep the user's task group across openings")

        input.usesKeyboard = true
        coordinator.toggle(button, inputEvent: .leftMouseUp)
        XCTAssertTrue(input.usesKeyboard, "Closing the visible popover must not reseed its focus appearance")
        popover.finishClosing()
        XCTAssertNil(input.forwardingWindow)
    }

    func testFirstScanLocationOpensOnlyAfterThePopoverCloses() throws {
        let store = EbbStore(), window = QuickActionTestWindow(), popover = ReviewTestPopover()
        let coordinator = QuickActionsCoordinator(store: store, popover: popover)
        defer { coordinator.detach(); window.contentView = nil }
        let button = NSButton(); window.contentView = button
        coordinator.toggle(button)
        let panel = try XCTUnwrap(popover.contentViewController as? NSHostingController<QuickActionsPanel>).rootView

        panel.choose(.chooseScanLocation)
        XCTAssertFalse(store.showStoragePicker)
        popover.finishClosing()
        XCTAssertTrue(store.showStoragePicker)
        XCTAssertEqual(store.section, .overview)

        store.showStoragePicker = false
        coordinator.toggle(button)
        panel.choose(.chooseScanLocation)
        store.busyAction = "Fixture operation"
        popover.finishClosing()
        XCTAssertFalse(store.showStoragePicker, "A location cannot be chosen after another operation makes the workspace busy")
    }

    func testSearchOpensOnlyAfterDismissalInTheOriginatingWindow() throws {
        let store = EbbStore(), window = QuickActionTestWindow(), popover = ReviewTestPopover()
        let coordinator = QuickActionsCoordinator(store: store, popover: popover)
        defer { coordinator.detach(); window.contentView = nil }
        let button = NSButton(); window.contentView = button
        coordinator.toggle(button)
        let panel = try XCTUnwrap(popover.contentViewController as? NSHostingController<QuickActionsPanel>).rootView
        panel.choose(.search(.apps))
        XCTAssertFalse(store.showCommands)
        XCTAssertNil(store.commandSearchOwner)
        XCTAssertNil(store.commandSearchGroup)
        popover.finishClosing()
        XCTAssertTrue(store.showCommands)
        XCTAssertTrue(store.commandSearchOwner === window)
        XCTAssertEqual(store.commandSearchGroup, .apps)
        store.showCommands = false; store.commandSearchOwner = nil
        coordinator.popoverDidClose(Notification(name: NSPopover.didCloseNotification, object: popover))
        XCTAssertFalse(store.showCommands)
        XCTAssertNil(store.commandSearchOwner)
        XCTAssertNil(store.commandSearchGroup)
    }

    func testChoosingLocationWaitsWhileScanIsStartingOrAccessIsBeingChecked() {
        let store = EbbStore()
        store.liveScan.command = .starting(.full, root: "/Volumes/Studio")
        QuickActionDestination.chooseScanLocation.perform(in: store)
        XCTAssertFalse(store.showStoragePicker)
        store.liveScan.command = .idle
        store.liveScan.checkingSavedLocation = true
        QuickActionDestination.chooseScanLocation.perform(in: store)
        XCTAssertFalse(store.showStoragePicker)
        store.liveScan.checkingSavedLocation = false
        QuickActionDestination.chooseScanLocation.perform(in: store)
        XCTAssertTrue(store.showStoragePicker)
    }

    func testPopoverAnchorStaysInsideItsPositioningViewAndTheWindowAtTheTrailingEdge() throws {
        let store = EbbStore(), popover = ReviewTestPopover()
        let window = QuickActionTestWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 600), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let coordinator = QuickActionsCoordinator(store: store, popover: popover)
        defer { coordinator.detach(); window.contentView = nil }
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 1000, height: 600)); window.contentView = content
        let button = NSButton(frame: NSRect(x: 870, y: 560, width: 120, height: 28)); content.addSubview(button)
        coordinator.toggle(button)
        let (rect, view) = try XCTUnwrap(popover.positioning, "The popover must be presented")
        XCTAssertTrue(view.bounds.contains(rect), "A rect outside its positioning view is never presented by AppKit: \(rect) in \(view.bounds)")
        let width = try XCTUnwrap(popover.contentViewController?.view).fittingSize.width
        XCTAssertLessThanOrEqual(view.convert(rect, to: nil).midX + width / 2, window.frame.width, "The popover stays inside the window")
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

    func testRelatedTasksUseTheExactWorkflowAfterDismissal() throws {
        let store = EbbStore(), window = QuickActionTestWindow(), popover = ReviewTestPopover()
        let coordinator = QuickActionsCoordinator(store: store, popover: popover)
        defer { coordinator.detach(); window.contentView = nil }
        let button = NSButton(); window.contentView = button
        let panel = try XCTUnwrap(popover.contentViewController as? NSHostingController<QuickActionsPanel>).rootView
        for command in QuickActionGroup.allCases.flatMap(\.relatedCommands) {
            store.section = .overview
            coordinator.toggle(button)
            panel.choose(.related(command.destination))
            XCTAssertEqual(store.section, .overview, command.id)
            popover.finishClosing()
            switch command.id {
            case "similar-images":
                XCTAssertEqual(store.section, .duplicates)
                XCTAssertEqual(store.duplicateMode, .images)
            case "similar-pdfs":
                XCTAssertEqual(store.section, .duplicates)
                XCTAssertEqual(store.duplicateMode, .pdfs)
            case "app-left-behind":
                XCTAssertEqual(store.section, .apps)
                XCTAssertEqual(store.appsState.page, .leftovers)
            case "app-updates":
                XCTAssertEqual(store.section, .apps)
                XCTAssertEqual(store.appsState.page, .updates)
            case "homebrew-updates":
                XCTAssertEqual(store.section, .homebrew)
                XCTAssertEqual(store.brewState.filter, .updates)
            case "open-settings":
                XCTAssertEqual(store.section, .settings)
            default:
                XCTFail("Missing route assertion for " + command.id)
            }
        }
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
