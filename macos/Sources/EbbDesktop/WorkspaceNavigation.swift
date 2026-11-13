import SwiftUI

struct WorkspaceNavigation: View {
    @Binding var selection: SidebarSection
    @State private var showingMore = false
    @State private var hovered: SidebarSection?
    @FocusState private var focused: SidebarSection?
    @FocusState private var moreFocused: Bool
    private let primary: [SidebarSection] = [.overview, .explore, .findings, .apps, .duplicates]

    var body: some View {
        VStack(spacing: 5) {
            VStack(spacing: 6) {
                Image(nsImage: NSApplication.shared.applicationIconImage).resizable().interpolation(.high).frame(width: 46, height: 46)
                Text("ebb").font(.system(size: 17, weight: .semibold))
            }.padding(.top, 14).padding(.bottom, 20).accessibilityElement(children: .ignore).accessibilityLabel("ebb")
            ForEach(primary) { section in item(section) }
            Spacer(minLength: 12)
            Button { showingMore.toggle() } label: {
                VStack(spacing: 7) {
                    Image(systemName: "ellipsis").font(.system(size: 21, weight: .medium))
                    Text("More").font(.system(size: 12, weight: .medium))
                }.frame(width: 74, height: 54)
                    .foregroundStyle(!primary.contains(selection) && selection != .settings ? EbbTheme.tide : EbbTheme.muted)
                    .background(moreFocused ? EbbTheme.selected : .clear, in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).focused($moreFocused).modifier(QuietFocusStyle()).help("Insights, scan history and removed files")
                .popover(isPresented: $showingMore, arrowEdge: .trailing) { WorkspaceMoreMenu(selection: $selection, showing: $showingMore) }
            item(.settings).padding(.bottom, 14)
        }.frame(width: 88).background(EbbTheme.panel.opacity(0.5))
            .overlay(alignment: .trailing) { Rectangle().fill(EbbTheme.line.opacity(0.55)).frame(width: 0.5) }
            .onChange(of: selection) { value in focused = value }
    }

    private func item(_ section: SidebarSection) -> some View {
        Button { selection = section } label: {
            VStack(spacing: 7) {
                Image(systemName: section.symbol).font(.system(size: 21, weight: selection == section ? .medium : .regular))
                Text(section.shortTitle).font(.system(size: 12, weight: .medium)).lineLimit(1)
            }.foregroundStyle(selection == section ? EbbTheme.tide : EbbTheme.muted)
                .frame(width: 74, height: 60)
                .background(selection == section ? EbbTheme.tide.opacity(0.1) : focused == section ? EbbTheme.selected : hovered == section ? EbbTheme.muted.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain).focused($focused, equals: section).modifier(QuietFocusStyle()).help(section.rawValue).accessibilityLabel(section.rawValue)
            .accessibilityValue(selection == section ? "Selected" : "")
            .onHover { hovered = $0 ? section : nil }
    }
}
