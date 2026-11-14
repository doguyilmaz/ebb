import AppKit
import SwiftUI

struct WorkspaceMoreMenu: NSViewRepresentable {
    @Binding var selection: SidebarSection

    func makeCoordinator() -> WorkspaceMoreMenuCoordinator { WorkspaceMoreMenuCoordinator(selection: $selection) }

    func makeNSView(context: Context) -> WorkspaceMoreButton {
        let button = WorkspaceMoreButton(frame: NSRect(x: 0, y: 0, width: 74, height: 54), pullsDown: true)
        button.removeAllItems()
        button.addItem(withTitle: "More")
        for section in [SidebarSection.sources, .homebrew, .history, .activity, .systemActivity, .maintenance, .background] {
            button.addItem(withTitle: section.rawValue)
            button.lastItem?.representedObject = section.rawValue
            button.lastItem?.image = NSImage(systemSymbolName: section.symbol, accessibilityDescription: nil)
        }
        button.target = context.coordinator
        button.action = #selector(WorkspaceMoreMenuCoordinator.choose(_:))
        button.setAccessibilityLabel("More")
        button.setAccessibilityHelp("Insights, Homebrew updates, history, removed files, system activity, maintenance and background items")
        return button
    }

    func updateNSView(_ button: WorkspaceMoreButton, context: Context) {
        context.coordinator.selection = $selection
        button.hasSelectedSection = [.sources, .homebrew, .history, .activity, .systemActivity, .maintenance, .background].contains(selection)
        for item in button.itemArray { item.state = item.representedObject as? String == selection.rawValue ? .on : .off }
        button.needsDisplay = true
    }
}
