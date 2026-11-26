import AppKit
import SwiftUI

struct WorkspaceQuickActionsMenu: NSViewRepresentable {
    let store: EbbStore
    func makeCoordinator() -> QuickActionsCoordinator { QuickActionsCoordinator(store: store) }
    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: "Quick actions", target: context.coordinator, action: #selector(QuickActionsCoordinator.toggle(_:)))
        button.image = NSImage(systemSymbolName: "bolt", accessibilityDescription: "Quick actions")
        button.imagePosition = .imageLeading; button.bezelStyle = .texturedRounded
        button.toolTip = "Choose a task for your files, apps or Mac"
        button.setAccessibilityLabel("Quick actions")
        button.setAccessibilityTitle("Quick actions")
        button.setAccessibilityIdentifier("quick-actions.open")
        button.setContentHuggingPriority(.required, for: .horizontal)
        return button
    }
    func updateNSView(_ button: NSButton, context: Context) {}
    static func dismantleNSView(_ button: NSButton, coordinator: QuickActionsCoordinator) {
        button.target = nil; button.action = nil; coordinator.detach()
    }
}
