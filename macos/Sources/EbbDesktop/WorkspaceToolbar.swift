import SwiftUI

struct WorkspaceToolbar: ToolbarContent {
    @ObservedObject var store: EbbStore

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) { Spacer() }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { store.showStoragePicker = true } label: { Label("Scan location", systemImage: "externaldrive.badge.plus") }
                .help("Choose a disk, cloud location or folder to scan").disabled(store.working)
            ScanControl(store: store)
            NativeCommandSearch(store: store).frame(width: 34, height: 28)
            WorkspaceQuickActionsMenu(store: store)
                .accessibilityLabel("Quick actions")
        }
    }
}
