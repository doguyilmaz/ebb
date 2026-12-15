import SwiftUI

struct WorkspaceNavigation: View {
    private static let toolsMark = EbbBrandMark.image(size: 20, monochrome: false)
    private static let workspaceMark = EbbBrandMark.image(size: 36, bands: true, monochrome: false)
    private enum Control: Hashable { case section(SidebarSection), more, back }

    @Binding var selection: SidebarSection
    @FocusState private var focused: Control?
    @StateObject private var input = WindowKeyboardInput.State()
    @StateObject private var state: WorkspaceNavigationState
    @Environment(\.colorSchemeContrast) private var contrast

    init(selection: Binding<SidebarSection>, state: WorkspaceNavigationState = .init()) {
        _selection = selection; _state = StateObject(wrappedValue: state)
    }

    var body: some View {
        VStack(spacing: 4) {
            if state.showsTools {
                HStack(spacing: 6) {
                    Image(nsImage: Self.toolsMark).frame(width: 20, height: 20)
                    Text("Tools").font(.system(size: 13, weight: .semibold))
                }.frame(height: 30).padding(.top, 8).padding(.bottom, 2)
                Button {
                    let transferFocus = input.usesKeyboard && focused == .back
                    let destination = state.returnToMain()
                    selection = destination
                    focused = transferFocus ? .section(destination) : nil
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                        Text("Back").font(.system(size: 12, weight: .medium))
                    }.foregroundStyle(EbbTheme.ink).frame(width: 74, height: 28)
                }.buttonStyle(WorkspaceNavigationItemStyle(cornerRadius: 8, focused: input.usesKeyboard && focused == .back))
                    .focused($focused, equals: .back).modifier(QuietFocusStyle())
                    .accessibilityIdentifier("workspace.navigation.back")
                    .help("Back to " + state.returnSection.rawValue).accessibilityLabel("Back to " + state.returnSection.rawValue)
                    .padding(.bottom, 4)
            } else {
                VStack(spacing: 4) {
                    Image(nsImage: Self.workspaceMark).frame(width: 36, height: 36)
                    Text("ebb").font(.system(size: 15, weight: .semibold))
                }.padding(.top, 10).padding(.bottom, 14).accessibilityElement(children: .ignore).accessibilityLabel("ebb")
            }
            ForEach(state.showsTools ? WorkspaceNavigationState.tools : WorkspaceNavigationState.primary) { section in
                item(section, symbol: section.symbol, title: section.navigationTitle, height: state.showsTools ? 52 : 58) { selection = section }
            }
            Spacer(minLength: 8)
            if !state.showsTools {
                item(nil, symbol: "ellipsis.circle", title: "More", height: 52) {
                    let transferFocus = input.usesKeyboard && focused == .more
                    state.showTools(from: selection)
                    focused = transferFocus ? .back : nil
                }.help("Show all tools in navigation").accessibilityLabel("More tools")
                    .accessibilityIdentifier("workspace.navigation.more")
            }
            item(.settings, symbol: SidebarSection.settings.symbol, title: SidebarSection.settings.navigationTitle, height: 52) { selection = .settings }
                .padding(.bottom, 12)
        }.frame(width: 88).frame(maxHeight: .infinity)
            .background(SidebarMaterial().ignoresSafeArea())
            .background(WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true))
            .overlay(alignment: .trailing) { WorkspaceDivider(axis: .vertical) }
            .animation(nil, value: state.showsTools)
            .onAppear { state.selectionChanged(selection) }
            .onChange(of: selection, perform: state.selectionChanged)
            .onMoveCommand(perform: moveFocus)
    }

    @ViewBuilder private func item(_ section: SidebarSection?, symbol: String, title: String, height: CGFloat, action: @escaping () -> Void) -> some View {
        let selected = section == selection
        let control = section.map(Control.section) ?? .more
        let button = Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 18)).imageScale(.medium)
                    .foregroundStyle(selected ? EbbTheme.tide : contrast == .increased ? EbbTheme.ink.opacity(0.85) : EbbTheme.secondary)
                    .frame(width: 28, height: 22)
                Text(title).font(.system(size: 12, weight: selected ? .semibold : .medium)).lineLimit(1)
            }.foregroundStyle(EbbTheme.ink)
                .frame(width: 74, height: height)
        }.buttonStyle(WorkspaceNavigationItemStyle(
            cornerRadius: 10,
            selected: selected,
            focused: input.usesKeyboard && focused == control,
            edgeHeight: WorkspaceNavigationItemStyle.edgeHeight(for: height)
        ))
            .focused($focused, equals: control)
            .modifier(QuietFocusStyle())
        if let section {
            button.help(section.rawValue).accessibilityLabel(section.rawValue)
                .accessibilityValue(selected ? "Selected" : "")
        } else {
            button
        }
    }

    private func moveFocus(_ direction: MoveCommandDirection) {
        guard let focused, direction == .up || direction == .down else { return }
        let pages = (state.showsTools ? WorkspaceNavigationState.tools : WorkspaceNavigationState.primary).map(Control.section)
        let controls = (state.showsTools ? [.back] + pages : pages + [.more]) + [.section(.settings)]
        guard let index = controls.firstIndex(of: focused) else { return }
        let destination = index + (direction == .up ? -1 : 1)
        if controls.indices.contains(destination) { self.focused = controls[destination] }
    }
}
