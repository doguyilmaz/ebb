import SwiftUI

struct WorkspaceNavigation: View {
    @Binding var selection: SidebarSection
    @FocusState private var focused: SidebarSection?
    @FocusState private var toolsSwitchFocused: Bool
    @StateObject private var state: WorkspaceNavigationState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(selection: Binding<SidebarSection>, state: WorkspaceNavigationState = .init()) {
        _selection = selection; _state = StateObject(wrappedValue: state)
    }

    var body: some View {
        VStack(spacing: 4) {
            if state.showsTools {
                HStack(spacing: 6) {
                    Image(nsImage: EbbBrandMark.image(size: 20, bands: false, monochrome: false)).frame(width: 20, height: 20)
                    Text("Tools").font(.system(size: 13, weight: .semibold))
                }.frame(height: 30).padding(.top, 8).padding(.bottom, 2)
                Button {
                    EbbMotion.fade(reduceMotion: reduceMotion) {
                        let destination = state.returnToMain()
                        selection = destination
                        focused = destination
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                        Text("Back").font(.system(size: 12, weight: .medium))
                    }.foregroundStyle(EbbTheme.ink).frame(width: 74, height: 28)
                }.buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 8, focused: toolsSwitchFocused))
                    .focused($toolsSwitchFocused).modifier(QuietFocusStyle())
                    .help("Back to " + state.returnSection.rawValue).accessibilityLabel("Back to " + state.returnSection.rawValue)
                    .padding(.bottom, 4)
            } else {
                VStack(spacing: 4) {
                    Image(nsImage: EbbBrandMark.image(size: 36, bands: true, monochrome: false)).frame(width: 36, height: 36)
                    Text("ebb").font(.system(size: 15, weight: .semibold))
                }.padding(.top, 10).padding(.bottom, 14).accessibilityElement(children: .ignore).accessibilityLabel("ebb")
            }
            ForEach(state.showsTools ? WorkspaceNavigationState.tools : WorkspaceNavigationState.primary) { section in
                item(section, symbol: section.symbol, title: section.navigationTitle, height: state.showsTools ? 52 : 58) { selection = section }
            }
            Spacer(minLength: 8)
            if !state.showsTools {
                item(nil, symbol: "ellipsis.circle", title: "More", height: 52) {
                    EbbMotion.fade(reduceMotion: reduceMotion) {
                        state.showTools(from: selection)
                        toolsSwitchFocused = false
                        focused = nil
                    }
                }.focused($toolsSwitchFocused).help("Show all tools in navigation").accessibilityLabel("More tools")
            }
            item(.settings, symbol: SidebarSection.settings.symbol, title: SidebarSection.settings.navigationTitle, height: 52) { selection = .settings }
                .padding(.bottom, 12)
        }.frame(width: 88).frame(maxHeight: .infinity)
            .background(SidebarMaterial().ignoresSafeArea())
            .overlay(alignment: .trailing) { WorkspaceDivider(axis: .vertical) }
            .animation(EbbMotion.fade(reduceMotion: reduceMotion), value: state.showsTools)
            .onAppear { state.selectionChanged(selection) }
            .onChange(of: selection) { value in state.selectionChanged(value); focused = value }
    }

    @ViewBuilder private func item(_ section: SidebarSection?, symbol: String, title: String, height: CGFloat, action: @escaping () -> Void) -> some View {
        let selected = section == selection
        let button = Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 18)).imageScale(.medium)
                    .foregroundStyle(selected ? EbbTheme.tide : EbbTheme.secondary)
                    .frame(width: 28, height: 22)
                Text(title).font(.system(size: 12, weight: selected ? .semibold : .medium)).lineLimit(1)
            }.foregroundStyle(EbbTheme.ink)
                .frame(width: 74, height: height)
        }.buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 10, selected: selected, focused: section.map { focused == $0 && !selected } ?? toolsSwitchFocused))
            .modifier(QuietFocusStyle())
        if let section {
            button.focused($focused, equals: section)
                .help(section.rawValue).accessibilityLabel(section.rawValue)
                .accessibilityValue(selected ? "Selected" : "")
        } else {
            button
        }
    }
}
