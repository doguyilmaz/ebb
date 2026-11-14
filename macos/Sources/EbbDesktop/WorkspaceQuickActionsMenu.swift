import SwiftUI

struct WorkspaceQuickActionsMenu: View {
    @ObservedObject var store: EbbStore

    var body: some View {
        Menu {
            ForEach(WorkspaceQuickAction.allCases) { action in
                Button { action.perform(in: store) } label: { Label(action.title, systemImage: action.symbol) }
            }
            Divider()
            Button("Check for changes") { Task { await store.scan(root: store.status?.last?.root, full: false) } }
                .disabled(store.working || store.status?.last == nil)
            Button("Refresh results") { Task { await store.refresh() } }
            Divider()
            Button("Background service…") { store.showServiceSettings = true }.disabled(store.reviewPlan != nil)
            Button("Help") { store.showHelp = true }
        } label: { Label("Quick actions", systemImage: "bolt").labelStyle(.titleAndIcon) }
        .help("Cleanup, app removal, large files and more")
        .accessibilityLabel("Quick actions")
    }
}
