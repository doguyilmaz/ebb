import SwiftUI

struct QuickActionsPanel: View {
    @ObservedObject var store: EbbStore
    let choose: (QuickActionDestination) -> Void
    @State var selectedGroup: QuickActionGroup = .space

    private var tint: Color {
        selectedGroup == .space ? EbbTheme.blue : selectedGroup == .apps ? EbbTheme.violet : EbbTheme.tide
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("What would you like to do?").font(.system(size: 18, weight: .semibold))
                    Text("Review the details before making changes.")
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                }
                Spacer(minLength: 0)
                QuickActionSearchButton { choose(.search) }
            }.padding(.horizontal, 6)
            Picker("Quick action group", selection: $selectedGroup) {
                ForEach(QuickActionGroup.allCases) { group in
                    Text(group.rawValue).tag(group)
                }
            }.pickerStyle(.segmented).labelsHidden().tint(EbbTheme.tide)
            VStack(alignment: .leading, spacing: 4) {
                Text(selectedGroup.guidance).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: 32, alignment: .topLeading)
                    .padding(.horizontal, 6)
                ForEach(selectedGroup.actions) { action in
                    QuickActionTile(action: action, tint: tint) { choose(.task(action)) }
                }
            }.frame(height: 272)
            Divider().opacity(0.5)
            HStack(spacing: 12) {
                Button("Check for changes") { choose(.changes) }.disabled(store.working || store.status?.last == nil)
                    .help("Check your last scan location for changes")
                Button("Refresh results") { choose(.refresh) }.help("Read the latest available results")
                Spacer(minLength: 0)
                Button("Service…") { choose(.service) }.disabled(store.reviewPlan != nil).help("Background service settings")
                Button("Help") { choose(.help) }
            }.font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).buttonStyle(.borderless).padding(.horizontal, 6)
        }.padding(16).frame(width: 440).foregroundStyle(EbbTheme.ink).background(EbbTheme.panel)
            .modifier(PopoverInitialFocusReset())
    }
}
