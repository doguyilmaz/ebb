import SwiftUI

struct QuickActionsPanel: View {
    @ObservedObject var store: EbbStore
    let choose: (QuickActionDestination) -> Void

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
            HStack(alignment: .top, spacing: 12) {
                ForEach(QuickActionGroup.allCases) { group in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(group.rawValue).font(.system(size: 13, weight: .semibold)).foregroundStyle(EbbTheme.secondary)
                            .padding(.horizontal, 12).padding(.bottom, 8)
                        ForEach(group.actions) { action in QuickActionTile(action: action, tint: group == .space ? EbbTheme.blue : group == .apps ? EbbTheme.violet : EbbTheme.tide) { choose(.task(action)) } }
                    }.frame(maxWidth: .infinity)
                }
            }
            Divider()
            HStack(spacing: 16) {
                Button("Check for changes") { choose(.changes) }.disabled(store.working || store.status?.last == nil)
                    .help("Check your last scan location for changes")
                Button("Refresh results") { choose(.refresh) }.help("Read the latest available results")
                Spacer(minLength: 0)
                Button("Service…") { choose(.service) }.disabled(store.reviewPlan != nil).help("Background service settings")
                Button("Help") { choose(.help) }
            }.font(.system(size: 12)).buttonStyle(.borderless).padding(.horizontal, 12)
        }.padding(18).frame(width: 660).foregroundStyle(EbbTheme.ink).background(EbbTheme.panel)
    }
}
