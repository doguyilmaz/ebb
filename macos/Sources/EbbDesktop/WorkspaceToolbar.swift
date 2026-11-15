import SwiftUI

struct WorkspaceToolbar: ToolbarContent {
    @ObservedObject var store: EbbStore

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) { Spacer() }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { Task { await store.browseForScan() } } label: { Label("Choose folder", systemImage: "folder.badge.plus") }
                .help("Scan a different folder").disabled(store.working)
            ScanControl(store: store)
            NativeCommandSearch(store: store).frame(width: 34, height: 28)
            WorkspaceQuickActionsMenu(store: store)
                .accessibilityLabel("Quick actions")
        }
    }
}
