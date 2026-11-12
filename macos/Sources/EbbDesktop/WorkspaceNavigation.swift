import SwiftUI

struct WorkspaceNavigation: View {
    @Binding var selection: SidebarSection
    @Namespace private var indicator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            ForEach(SidebarSection.allCases) { section in
                Button { selection = section } label: {
                    HStack(spacing: 7) {
                        Image(systemName: section.symbol).font(.system(size: 12, weight: .medium))
                        Text(section.rawValue).font(.system(size: 12, weight: selection == section ? .semibold : .regular))
                    }.foregroundStyle(selection == section ? Color.primary : .secondary)
                        .padding(.horizontal, 12).frame(height: 32)
                        .background {
                            if selection == section {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(.primary.opacity(0.07))
                                    .matchedGeometryEffect(id: "active", in: indicator)
                            }
                        }.contentShape(RoundedRectangle(cornerRadius: 8))
                }.buttonStyle(.plain).accessibilityValue(selection == section ? "Selected" : "")
            }
            Spacer(minLength: 0)
        }.padding(.horizontal, 20).padding(.vertical, 10)
            .background(.bar)
            .overlay(alignment: .bottom) { Rectangle().fill(.primary.opacity(0.07)).frame(height: 0.5) }
            .animation(reduceMotion ? nil : .interactiveSpring(response: 0.28, dampingFraction: 0.88), value: selection)
    }
}
