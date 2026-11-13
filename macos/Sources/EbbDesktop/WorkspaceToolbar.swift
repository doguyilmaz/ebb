import SwiftUI

struct WorkspaceToolbar: ToolbarContent {
    @ObservedObject var store: EbbStore

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) { Spacer() }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { Task { await store.browseForScan() } } label: { Label("Choose folder", systemImage: "folder.badge.plus") }
                .help("Scan a different folder").disabled(store.working)
            ScanControl(store: store)
            Button { store.showCommands.toggle() } label: { Label("Search", systemImage: "magnifyingglass") }
                .help("Find files and actions · ⌘K")
                .popover(isPresented: $store.showCommands) { EbbCommandPalette(store: store) }
            WorkspaceQuickActionsMenu(store: store)
        }
    }
}
