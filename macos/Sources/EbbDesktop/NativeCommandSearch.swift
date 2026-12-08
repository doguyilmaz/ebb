import AppKit
import SwiftUI

struct NativeCommandSearch: NSViewRepresentable {
    @ObservedObject var store: EbbStore
    func makeCoordinator() -> CommandSearchCoordinator { CommandSearchCoordinator(store: store) }
    func makeNSView(context: Context) -> CommandSearchButton {
        let button = CommandSearchButton()
        button.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
        button.imagePosition = .imageOnly
        button.bezelStyle = .texturedRounded
        button.focusRingType = .none
        button.toolTip = "Search tasks and files · ⌘K"
        button.setAccessibilityLabel("Search tasks and files")
        button.target = context.coordinator
        button.action = #selector(CommandSearchCoordinator.toggle(_:))
        context.coordinator.button = button
        button.windowReady = { [weak coordinator = context.coordinator] in coordinator?.updatePresentation() }
        return button
    }
    func updateNSView(_ button: CommandSearchButton, context: Context) {
        context.coordinator.store = store
        context.coordinator.reduceMotion = context.environment.accessibilityReduceMotion
        // Toolbar views can inherit the system appearance even when the
        // workspace has an explicit SwiftUI color scheme.
        context.coordinator.appearance = NSAppearance(named: context.environment.colorScheme == .dark ? .darkAqua : .aqua)
        context.coordinator.updatePresentation()
    }
    static func dismantleNSView(_ button: CommandSearchButton, coordinator: CommandSearchCoordinator) {
        button.windowReady = nil
        coordinator.dismantle()
    }
}
