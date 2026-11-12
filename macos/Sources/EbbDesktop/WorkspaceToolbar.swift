import SwiftUI

struct WorkspaceToolbar: ToolbarContent {
    @ObservedObject var store: EbbStore

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) { Spacer() }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { store.showCommands.toggle() } label: { Label("Search", systemImage: "magnifyingglass") }
                .help("Find files, folders and commands · ⌘K")
                .popover(isPresented: $store.showCommands) { EbbCommandPalette(store: store) }
            Button { Task { await store.refresh() } } label: { Label("Refresh", systemImage: "arrow.clockwise") }.help("Refresh · ⌘R")
            Button { store.showHelp = true } label: { Label("Help", systemImage: "questionmark.circle") }
        }
    }
}
