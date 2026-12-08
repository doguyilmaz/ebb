import AppKit
import SwiftUI

@MainActor
final class BackgroundFilterPickerCoordinator: NSObject {
    var selection: Binding<BackgroundItemFilter>
    init(selection: Binding<BackgroundItemFilter>) { self.selection = selection }
    @objc func choose(_ control: NSSegmentedControl) {
        guard BackgroundItemFilter.allCases.indices.contains(control.selectedSegment) else { return }
        selection.wrappedValue = BackgroundItemFilter.allCases[control.selectedSegment]
    }
}
