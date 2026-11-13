import AppKit
import SwiftUI

struct CleanupGroupCheckbox: NSViewRepresentable {
    let title: String
    let selection: CleanupGroupSelection
    let enabled: Bool
    let toggle: () -> Void

    func makeCoordinator() -> CleanupGroupCheckboxCoordinator { CleanupGroupCheckboxCoordinator(toggle: toggle) }
    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(checkboxWithTitle: "", target: context.coordinator, action: #selector(CleanupGroupCheckboxCoordinator.activate(_:)))
        button.controlSize = .small
        button.allowsMixedState = true
        return button
    }
    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.toggle = toggle
        button.isEnabled = enabled
        button.state = selection == .all ? .on : selection == .partial ? .mixed : .off
        button.setAccessibilityLabel(title)
    }
}
