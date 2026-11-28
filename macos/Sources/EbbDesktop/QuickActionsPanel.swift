import SwiftUI

struct QuickActionsPanel: View {
    static let width: CGFloat = 520
    private static let mark = EbbBrandMark.image(size: 25)

    @ObservedObject var store: EbbStore
    @ObservedObject private(set) var input: WindowKeyboardInput.State
    let choose: (QuickActionDestination) -> Void
    @State var selectedGroup: QuickActionGroup = .space
    @FocusState private var focus: QuickActionFocus?

    init(store: EbbStore, input: WindowKeyboardInput.State = .init(), choose: @escaping (QuickActionDestination) -> Void,
         selectedGroup: QuickActionGroup = .space) {
        self.store = store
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
                    .onMoveCommand { direction in
                        if direction == .down { focus = .group(selectedGroup) }
                    }
            }.padding(.horizontal, 2)
            QuickActionsScanContext(store: store, source: source, usesKeyboard: input.usesKeyboard, choose: choose)
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(QuickActionGroup.allCases) { group in
                        QuickActionGroupButton(group: group, selected: group == selectedGroup,
                            usesKeyboard: input.usesKeyboard, focus: $focus) { selectedGroup = group }
                            .onMoveCommand(perform: moveFocus)
                    }
                    Spacer(minLength: 6)
                    Text(selectedGroup.guidance).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .lineLimit(4).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                    Text("Arrow keys to move").font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                        .padding(.horizontal, 8).padding(.bottom, 8)
                        .opacity(input.usesKeyboard ? 1 : 0).accessibilityHidden(true)
                }
                .padding(5).frame(width: 160, height: 254).background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(selectedGroup.actions) { action in
                        QuickActionTile(title: action.title, symbol: action.symbol, hint: action.searchHint,
                                        usesKeyboard: input.usesKeyboard, target: .task(action), focus: $focus) { choose(.task(action)) }
                            .onMoveCommand(perform: moveFocus)
                    }
                    WorkspaceDivider().padding(.vertical, 4).padding(.horizontal, 8)
                    ForEach(selectedGroup.relatedCommands) { command in
                        QuickActionTile(title: command.title, symbol: command.symbol, hint: command.hint,
                                        usesKeyboard: input.usesKeyboard, target: .related(command.id), focus: $focus,
                                        compact: true) { choose(.related(command.destination)) }
                            .onMoveCommand(perform: moveFocus)
                    }
                }
            }
            WorkspaceDivider()
            HStack(spacing: 12) {
                Button("Refresh results") { choose(.refresh) }.help("Read the latest available results")
                Spacer(minLength: 0)
                Button("Service…") { choose(.service) }.disabled(store.reviewPlan != nil).help("Background service settings")
                Button("Help") { choose(.help) }
            }.buttonStyle(.borderless)
                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 6)
        }.padding(16).frame(width: Self.width).foregroundStyle(EbbTheme.ink).background(EbbTheme.panel).tint(EbbTheme.tide)
            .background(WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true))
    }

    private func moveFocus(_ direction: MoveCommandDirection) {
        guard let focus else { return }
        if direction == .right, case .group(let group) = focus { selectedGroup = group }
        guard let next = focus.moving(direction, in: selectedGroup) else { return }
        if case .group(let group) = next { selectedGroup = group }
        self.focus = next
    }
}
