import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class NativeSafetyPickerTests: XCTestCase {
    func testNativeSelectionUpdatesSafetyAndIgnoresMissingSegment() {
        var selected = "all"
        let coordinator = NativeSafetyPickerCoordinator(selection: Binding(get: { selected }, set: { selected = $0 }))
        let control = NSSegmentedControl(labels: NativeSafetyPicker.titles, trackingMode: .selectOne, target: nil, action: nil)
        control.selectedSegment = 2
        coordinator.choose(control)
        XCTAssertEqual(selected, "caution")
        control.selectedSegment = -1
        coordinator.choose(control)
        XCTAssertEqual(selected, "caution")
    }

    func testDismantlingReleasesTheSelectionOwner() {
        weak var released: FindingsState?
        var coordinator: NativeSafetyPickerCoordinator?
        do {
            let state = FindingsState()
            released = state
            coordinator = NativeSafetyPickerCoordinator(selection: Binding(get: { state.safety }, set: { state.safety = $0 }))
        }
        XCTAssertNotNil(released)
        coordinator?.detach()
        XCTAssertNil(released)
    }
}
