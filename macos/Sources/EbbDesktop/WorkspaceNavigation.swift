import SwiftUI

struct WorkspaceNavigation: View {
    @Binding var selection: SidebarSection
    @Namespace private var indicator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(width: 30, height: 30)
                .padding(.top, 14).padding(.bottom, 12).accessibilityHidden(true)
            ForEach(SidebarSection.allCases.filter { $0 != .settings }) { section in item(section) }
            Spacer(minLength: 12)
            item(.settings).padding(.bottom, 12)
        }.frame(width: 76).background(EbbTheme.panel.opacity(0.5))
            .overlay(alignment: .trailing) { Rectangle().fill(EbbTheme.line.opacity(0.55)).frame(width: 0.5) }
            .animation(reduceMotion ? nil : .interactiveSpring(response: 0.3, dampingFraction: 0.88), value: selection)
    }

    private func item(_ section: SidebarSection) -> some View {
        Button { selection = section } label: {
            VStack(spacing: 5) {
                Image(systemName: section.symbol).font(.system(size: 18, weight: selection == section ? .semibold : .regular))
                Text(section.shortTitle).font(.system(size: 9, weight: .medium))
            }.foregroundStyle(selection == section ? section.accent : EbbTheme.muted)
                .frame(width: 58, height: 49)
                .background {
                    if selection == section {
                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(section.accent.opacity(0.13))
                            .matchedGeometryEffect(id: "active", in: indicator)
                    }
                }.contentShape(RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain).help(section.rawValue).accessibilityLabel(section.rawValue)
            .accessibilityValue(selection == section ? "Selected" : "")
    }
}
