import SwiftUI

struct WorkspaceNavigation: View {
    @Binding var selection: SidebarSection
    @State private var hovered: SidebarSection?
    @FocusState private var focused: SidebarSection?
    @FocusState private var toolsSwitchFocused: Bool
    @State private var toolsSwitchHovered = false
    @StateObject private var state: WorkspaceNavigationState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(selection: Binding<SidebarSection>, state: WorkspaceNavigationState = .init()) {
        _selection = selection; _state = StateObject(wrappedValue: state)
    }

    var body: some View {
        VStack(spacing: 5) {
            if state.showsTools {
                HStack(spacing: 6) {
                    Image(nsImage: EbbBrandMark.image(size: 22, bands: false, monochrome: false)).frame(width: 22, height: 22)
                    Text("Tools").font(.system(size: 13, weight: .semibold))
                }.frame(height: 32).padding(.top, 14).padding(.bottom, 4)
                Button {
                    EbbMotion.fade(reduceMotion: reduceMotion) {
                        let destination = state.returnToMain()
                        selection = destination
                        focused = destination
                    }
                } label: {
                    Label("Back", systemImage: "chevron.left").font(.system(size: 12, weight: .medium)).frame(width: 74, height: 32)
                        .background(toolsSwitchFocused ? EbbTheme.selected : toolsSwitchHovered ? EbbTheme.muted.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 8))
                }.buttonStyle(.plain).focused($toolsSwitchFocused).modifier(QuietFocusStyle()).help("Back to " + state.returnSection.rawValue).accessibilityLabel("Back to " + state.returnSection.rawValue).onHover { toolsSwitchHovered = $0 }
            } else {
              VStack(spacing: 6) {
                Image(nsImage: EbbBrandMark.image(size: 46, bands: true, monochrome: false)).frame(width: 46, height: 46)
                Text("ebb").font(.system(size: 17, weight: .semibold))
            }.padding(.top, 14).padding(.bottom, 20).accessibilityElement(children: .ignore).accessibilityLabel("ebb")
            }
            ForEach(state.showsTools ? WorkspaceNavigationState.tools : WorkspaceNavigationState.primary) { section in item(section, height: state.showsTools ? 54 : 60) }
            Spacer(minLength: 8)
            if !state.showsTools {
                Button {
                    EbbMotion.fade(reduceMotion: reduceMotion) {
                        state.showTools(from: selection)
                        toolsSwitchFocused = false
                        focused = nil
                    }
                } label: {
                    VStack(spacing: 7) {
                        Image(systemName: "square.grid.3x3").font(.system(size: 20))
                        Text("More").font(.system(size: 12, weight: .medium))
                    }.foregroundStyle(EbbTheme.muted).frame(width: 74, height: 54)
                        .background(toolsSwitchFocused ? EbbTheme.selected : toolsSwitchHovered ? EbbTheme.muted.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 10)).contentShape(RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(.plain).focused($toolsSwitchFocused).modifier(QuietFocusStyle()).help("Show all tools in navigation").accessibilityLabel("More tools").onHover { toolsSwitchHovered = $0 }
            }
            item(.settings).padding(.bottom, 14)
        }.frame(width: 88).background(EbbTheme.panel.opacity(0.5))
            .overlay(alignment: .trailing) { WorkspaceDivider(axis: .vertical) }
            .animation(EbbMotion.fade(reduceMotion: reduceMotion), value: state.showsTools)
            .onAppear { state.selectionChanged(selection) }
            .onChange(of: selection) { value in state.selectionChanged(value); focused = value }
    }

    private func item(_ section: SidebarSection, height: CGFloat = 60) -> some View {
        Button { selection = section } label: {
            VStack(spacing: 7) {
                Image(systemName: section.symbol).font(.system(size: 21, weight: selection == section ? .medium : .regular))
                Text(section.navigationTitle).font(.system(size: 12, weight: .medium)).lineLimit(1)
            }.foregroundStyle(selection == section ? EbbTheme.tide : EbbTheme.muted)
                .frame(width: 74, height: height)
                .background(selection == section ? EbbTheme.tide.opacity(0.1) : focused == section ? EbbTheme.selected : hovered == section ? EbbTheme.muted.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain).focused($focused, equals: section).modifier(QuietFocusStyle()).help(section.rawValue).accessibilityLabel(section.rawValue)
            .accessibilityValue(selection == section ? "Selected" : "")
            .onHover { hovered = $0 ? section : nil }
    }
}
