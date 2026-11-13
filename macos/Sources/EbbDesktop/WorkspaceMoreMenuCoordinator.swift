import AppKit
import SwiftUI

@MainActor
final class WorkspaceMoreMenuCoordinator: NSObject {
    var selection: Binding<SidebarSection>

    init(selection: Binding<SidebarSection>) { self.selection = selection }

    @objc func choose(_ sender: NSPopUpButton) {
        guard let raw = sender.selectedItem?.representedObject as? String, let section = SidebarSection(rawValue: raw) else { return }
        selection.wrappedValue = section
    }
}
