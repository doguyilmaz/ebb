import SwiftUI

struct QuickActionsPanel: View {
    @ObservedObject var store: EbbStore
    let choose: (QuickActionDestination) -> Void
    @State var selectedGroup: QuickActionGroup = .space

    private var tint: Color {
        selectedGroup == .space ? EbbTheme.blue : selectedGroup == .apps ? EbbTheme.violet : EbbTheme.tide
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("What would you like to do?").font(.system(size: 21, weight: .semibold))
                    Text("Review the details before making changes.")
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                }
                Spacer(minLength: 0)
                Button { choose(.search) } label: {
                    Label("Search…", systemImage: "magnifyingglass")
                }.buttonStyle(.bordered).help("Search all tasks, files and pages · ⌘K")
            }.padding(.horizontal, 12)
            HStack(spacing: 8) {
                ForEach(QuickActionGroup.allCases) { group in
                    QuickActionGroupButton(group: group, selected: selectedGroup == group) { selectedGroup = group }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(selectedGroup.guidance).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: 32, alignment: .topLeading)
                    .padding(.horizontal, 12)
                ForEach(selectedGroup.actions) { action in
                    QuickActionTile(action: action, tint: tint) { choose(.task(action)) }
                }
            }.frame(height: 272)
            Divider()
            HStack(spacing: 16) {
                Button("Check for changes") { choose(.changes) }.disabled(store.working || store.status?.last == nil)
                    .help("Check your last scan location for changes")
                Button("Refresh results") { choose(.refresh) }.help("Read the latest available results")
                Spacer(minLength: 0)
                Button("Service…") { choose(.service) }.disabled(store.reviewPlan != nil).help("Background service settings")
                Button("Help") { choose(.help) }
            }.font(.system(size: 12)).buttonStyle(.borderless).padding(.horizontal, 12)
        }.padding(18).frame(width: 620).foregroundStyle(EbbTheme.ink).background(EbbTheme.panel)
    }
}
