import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class SearchFieldActionTests: XCTestCase {
    func testPastingAnEquivalentLookingPathPublishesItsNewSpelling() {
        var filter = "/Caf\u{e9}/Studio.app"
        let coordinator = SearchFieldCoordinator(text: Binding(get: { filter }, set: { filter = $0 }))
        let field = NativeSearchField.makeField(coordinator: coordinator)
        defer { coordinator.detach() }
        let pasted = "/Cafe\u{301}/Studio.app"
        field.stringValue = pasted
        coordinator.searchChanged(field)
        XCTAssertTrue(FilePathKey.matches(filter, pasted))
    }

    func testNativeCancelWithoutAFieldEditorPublishesTheClearedFilter() throws {
        var filter = "Studio", updates = 0
        let coordinator = SearchFieldCoordinator(text: Binding(get: { filter }, set: { filter = $0; updates += 1 }))
        let field = NativeSearchField.makeField(coordinator: coordinator)
        field.frame = CGRect(x: 0, y: 0, width: 300, height: 24); field.stringValue = filter
        let window = NSWindow(contentRect: field.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = field
        defer { coordinator.detach(); window.contentView = nil }
        XCTAssertNil(field.currentEditor())
        let cell = try XCTUnwrap(field.cell as? NSSearchFieldCell)
        try XCTUnwrap(cell.cancelButtonCell).performClick(field)
        XCTAssertEqual(field.stringValue, "")
        XCTAssertEqual(filter, "")
        XCTAssertEqual(updates, 1)
        coordinator.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
        XCTAssertEqual(updates, 1, "Native action and editor notifications must not publish the same change twice")
    }

    func testDisabledForeignAndRetiredSearchActionsCannotPublish() {
        var filter = "Studio"
        let coordinator = SearchFieldCoordinator(text: Binding(get: { filter }, set: { filter = $0 }))
        let field = NativeSearchField.makeField(coordinator: coordinator)
        field.isEnabled = false; field.stringValue = "Disabled"
        coordinator.searchChanged(field); XCTAssertEqual(filter, "Studio")
        field.isEnabled = true
        let foreign = NSSearchField(); foreign.stringValue = "Foreign"
        coordinator.searchChanged(foreign); XCTAssertEqual(filter, "Studio")
        field.stringValue = "Current"; coordinator.searchChanged(field); XCTAssertEqual(filter, "Current")
        coordinator.detach(); field.stringValue = "Retired"; coordinator.searchChanged(field)
        XCTAssertEqual(filter, "Current"); XCTAssertNil(field.target); XCTAssertNil(field.delegate); XCTAssertNil(field.action)
    }

    func testDismantlingReleasesTheSearchBindingOwner() {
        var owner: PreferencesState? = PreferencesState()
        weak var released = owner
        let coordinator = SearchFieldCoordinator(text: Binding(get: { [state = owner!] in state.root }, set: { [state = owner!] in state.root = $0 }))
        let field = NativeSearchField.makeField(coordinator: coordinator)
        owner = nil; XCTAssertNotNil(released)
        NativeSearchField.dismantleNSView(SearchFieldControl(field: field), coordinator: coordinator)
        XCTAssertNil(released)
    }
}
