import AppKit
import SwiftUI

@MainActor
final class NativeSafetyPickerCoordinator: NSObject {
    var selection: Binding<String>

    init(selection: Binding<String>) { self.selection = selection }

    @objc func choose(_ sender: NSSegmentedControl) {
        guard NativeSafetyPicker.values.indices.contains(sender.selectedSegment) else { return }
        selection.wrappedValue = NativeSafetyPicker.values[sender.selectedSegment]
    }

    func detach() { selection = .constant("all") }
}
