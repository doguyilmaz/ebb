import SwiftUI

struct WorkspaceNavigation: View {
    @Binding var selection: SidebarSection

    var body: some View {
        VStack(spacing: 8) {
            VStack(spacing: 6) {
                Image(nsImage: NSApplication.shared.applicationIconImage).resizable().interpolation(.high).frame(width: 50, height: 50)
                Text("ebb").font(.system(size: 17, weight: .semibold))
            }.padding(.top, 16).padding(.bottom, 16).accessibilityElement(children: .ignore).accessibilityLabel("ebb")
            ForEach(SidebarSection.allCases.filter { $0 != .settings }) { section in item(section) }
            Spacer(minLength: 12)
            item(.settings).padding(.bottom, 14)
        }.frame(width: 100).background(EbbTheme.panel.opacity(0.5))
            .overlay(alignment: .trailing) { Rectangle().fill(EbbTheme.line.opacity(0.55)).frame(width: 0.5) }
    }

    private func item(_ section: SidebarSection) -> some View {
        Button { selection = section } label: {
            VStack(spacing: 7) {
                Image(systemName: section.symbol).font(.system(size: 21, weight: selection == section ? .semibold : .regular))
                Text(section.shortTitle).font(.system(size: 13, weight: .medium)).lineLimit(1)
            }.foregroundStyle(selection == section ? section.accent : EbbTheme.muted)
                .frame(width: 82, height: 56)
                .background(selection == section ? section.accent.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 13))
                .contentShape(RoundedRectangle(cornerRadius: 13))
        }.buttonStyle(.plain).help(section.rawValue).accessibilityLabel(section.rawValue)
            .accessibilityValue(selection == section ? "Selected" : "")
    }
}
