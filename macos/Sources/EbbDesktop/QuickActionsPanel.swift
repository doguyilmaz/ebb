import SwiftUI

struct QuickActionsPanel: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var live: LiveScanState
    @ObservedObject private(set) var input: WindowKeyboardInput.State
    let choose: (QuickActionDestination) -> Void
    @State var selectedGroup: QuickActionGroup = .space

    init(store: EbbStore, input: WindowKeyboardInput.State = .init(), choose: @escaping (QuickActionDestination) -> Void,
         selectedGroup: QuickActionGroup = .space) {
        self.store = store
        live = store.liveScan
        self.input = input
        self.choose = choose
        _selectedGroup = State(initialValue: selectedGroup)
    }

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
                QuickActionSearchButton(usesKeyboard: input.usesKeyboard) { choose(.search(selectedGroup)) }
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
                    QuickActionTile(action: action, usesKeyboard: input.usesKeyboard) { choose(.task(action)) }
                }
            }.frame(height: 272)
            WorkspaceDivider()
            VStack(alignment: .leading, spacing: 8) {
                Label(source.scan?.root ?? "Scan a disk or folder to see what uses space.", systemImage: "folder")
                    .lineLimit(1).truncationMode(.middle).help(source.scan?.root ?? "Choose a disk or folder to scan")
                    .frame(height: 16)
                    .accessibilityLabel(source.scan.map { "Last scan folder: " + $0.root } ?? "Scan a disk or folder to see what uses space.")
                HStack(spacing: 12) {
                    if let scan = source.scan, !store.savedLocationNeedsChoice {
                        Button("Check for changes") { choose(.changes(source)) }.disabled(!source.canCheckChanges(in: store))
                            .help("Check for changes in " + scan.root)
                    } else {
                        Button("Choose a scan location…") { choose(.chooseScanLocation) }.foregroundStyle(EbbTheme.tide)
                            .disabled(store.working)
                            .help("Review locations before starting a scan")
                    }
                    Button("Refresh results") { choose(.refresh) }.help("Read the latest available results")
                    Spacer(minLength: 0)
                    Button("Service…") { choose(.service) }.disabled(store.reviewPlan != nil).help("Background service settings")
                    Button("Help") { choose(.help) }
                }.buttonStyle(.borderless)
            }.font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 6)
        }.padding(16).frame(width: 440).foregroundStyle(EbbTheme.ink).background(EbbTheme.panel).tint(EbbTheme.tide)
            .background(WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true))
    }
}
