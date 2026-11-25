import SwiftUI

struct QuickActionsPanel: View {
    @ObservedObject var store: EbbStore
    let choose: (QuickActionDestination) -> Void
    @State var selectedGroup: QuickActionGroup = .space

    var body: some View {
        let source = SavedScanSource(store: store)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "bolt").font(.system(size: 16, weight: .medium)).foregroundStyle(EbbTheme.tide)
                    .frame(width: 32, height: 32).background(EbbTheme.selected, in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Quick actions").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                    Text("Choose a task to review its options.")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }
                Spacer(minLength: 0)
                QuickActionSearchButton { choose(.search) }
            }.padding(.horizontal, 6)
            Picker("Quick action group", selection: $selectedGroup) {
                ForEach(QuickActionGroup.allCases) { group in
                    Text(group.rawValue).tag(group)
                }
            }.pickerStyle(.segmented).labelsHidden().padding(.horizontal, 6)
            VStack(alignment: .leading, spacing: 4) {
                Text(selectedGroup.guidance).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: 32, alignment: .topLeading)
                    .padding(.horizontal, 6)
                ForEach(selectedGroup.actions) { action in
                    QuickActionTile(action: action) { choose(.task(action)) }
                }
            }.frame(height: 272)
            WorkspaceDivider()
            VStack(alignment: .leading, spacing: 8) {
                Label(source.scan?.root ?? "Scan a location to check for changes", systemImage: "folder")
                    .lineLimit(1).truncationMode(.middle).help(source.scan?.root ?? "Choose a scan location in Storage")
                    .frame(height: 16)
                    .accessibilityLabel(source.scan.map { "Last scan folder: " + $0.root } ?? "Scan a location to check for changes")
                HStack(spacing: 12) {
                    Button("Check for changes") { choose(.changes(source)) }.disabled(!source.canCheckChanges(in: store))
                        .help(source.scan.map { "Check for changes in " + $0.root } ?? "Scan a location first")
                    Button("Refresh results") { choose(.refresh) }.help("Read the latest available results")
                    Spacer(minLength: 0)
                    Button("Service…") { choose(.service) }.disabled(store.reviewPlan != nil).help("Background service settings")
                    Button("Help") { choose(.help) }
                }.buttonStyle(.borderless)
            }.font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 6)
        }.padding(16).frame(width: 440).foregroundStyle(EbbTheme.ink).background(EbbTheme.panel).tint(EbbTheme.tide)
    }
}
