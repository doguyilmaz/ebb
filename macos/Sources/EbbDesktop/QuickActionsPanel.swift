import SwiftUI

struct QuickActionsPanel: View {
    static let width: CGFloat = 500
    private static let mark = EbbBrandMark.image(size: 25)

    @ObservedObject var store: EbbStore
    @ObservedObject private var live: LiveScanState
    @ObservedObject private(set) var input: WindowKeyboardInput.State
    let choose: (QuickActionDestination) -> Void
    @State var selectedGroup: QuickActionGroup = .space
    @FocusState private var focusedGroup: QuickActionGroup?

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
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 11) {
                Image(nsImage: Self.mark).renderingMode(.template).foregroundStyle(EbbTheme.tide)
                    .frame(width: 28, height: 30)
                    .accessibilityHidden(true)
                Text("Quick actions").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 6)
                QuickActionSearchButton(usesKeyboard: input.usesKeyboard) { choose(.search(selectedGroup)) }
            }.padding(.horizontal, 2)
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(QuickActionGroup.allCases) { group in
                        QuickActionGroupButton(group: group, selected: group == selectedGroup,
                            usesKeyboard: input.usesKeyboard, focus: $focusedGroup) { selectedGroup = group }
                            .onMoveCommand(perform: moveGroup)
                    }
                    Spacer(minLength: 6)
                    Text(selectedGroup.guidance).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .lineLimit(4).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8).padding(.bottom, 8)
                }
                .padding(5).frame(width: 160, height: 254).background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(selectedGroup.actions) { action in
                        QuickActionTile(title: action.title, symbol: action.symbol, hint: action.searchHint,
                                        usesKeyboard: input.usesKeyboard) { choose(.task(action)) }
                    }
                    WorkspaceDivider().padding(.vertical, 4).padding(.horizontal, 8)
                    ForEach(selectedGroup.relatedCommands) { command in
                        QuickActionTile(title: command.title, symbol: command.symbol, hint: command.hint,
                                        usesKeyboard: input.usesKeyboard, compact: true) { choose(.related(command.destination)) }
                    }
                }
            }
            WorkspaceDivider()
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Label(source.scan?.root ?? "Scan a disk or folder to see what uses space.", systemImage: "folder")
                        .lineLimit(1).truncationMode(.middle).help(source.scan?.root ?? "Choose a disk or folder to scan")
                        .accessibilityLabel(source.scan.map { "Last scan folder: " + $0.root } ?? "Scan a disk or folder to see what uses space.")
                    if store.savedLocationNeedsChoice {
                        Spacer(minLength: 0)
                        Label("Location unavailable", systemImage: "exclamationmark.circle")
                            .foregroundStyle(EbbTheme.warning).lineLimit(1).fixedSize()
                    }
                }.frame(height: 16)
                HStack(spacing: 10) {
                    Group {
                        if let scan = source.scan, !store.savedLocationNeedsChoice {
                            Button("Check for changes") { choose(.changes(source)) }.disabled(!source.canCheckChanges(in: store))
                                .help("Check for changes in " + scan.root)
                        } else {
                            Button("Choose a scan location…") { choose(.chooseScanLocation) }.foregroundStyle(EbbTheme.tide)
                                .disabled(store.working)
                                .help("Review locations before starting a scan")
                        }
                    }
                    .frame(width: 155, alignment: .leading)
                    Button("Refresh results") { choose(.refresh) }.help("Read the latest available results")
                    Spacer(minLength: 0)
                    Button("Service…") { choose(.service) }.disabled(store.reviewPlan != nil).help("Background service settings")
                    Button("Help") { choose(.help) }
                }.buttonStyle(.borderless)
            }.font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 6)
        }.padding(16).frame(width: Self.width).foregroundStyle(EbbTheme.ink).background(EbbTheme.panel).tint(EbbTheme.tide)
            .background(WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true))
    }

    private func moveGroup(_ direction: MoveCommandDirection) {
        guard let focusedGroup, let index = QuickActionGroup.allCases.firstIndex(of: focusedGroup) else { return }
        let offset: Int
        switch direction {
        case .up, .left: offset = -1
        case .down, .right: offset = 1
        @unknown default: return
        }
        let next = index + offset
        guard QuickActionGroup.allCases.indices.contains(next) else { return }
        let group = QuickActionGroup.allCases[next]
        selectedGroup = group
        self.focusedGroup = group
    }
}
