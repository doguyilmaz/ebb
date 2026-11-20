import SwiftUI

struct QuickActionGroupButton: View {
    let group: QuickActionGroup
    let selected: Bool
    let choose: () -> Void
    @FocusState private var focused: Bool

    private var tint: Color {
        group == .space ? EbbTheme.blue : group == .apps ? EbbTheme.violet : EbbTheme.tide
    }

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 8) {
                Image(systemName: group.symbol).font(.system(size: 15))
                Text(group.rawValue).font(.system(size: 13, weight: .semibold))
            }.foregroundStyle(selected ? tint : EbbTheme.secondary)
                .frame(maxWidth: .infinity).frame(height: 42)
        }.buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 9, selected: selected, tint: tint, selectedFillOpacity: 0.12, hoverFill: EbbTheme.raised, pressedFill: EbbTheme.selected, showsBorder: true, focused: focused))
            .focused($focused).modifier(QuietFocusStyle())
            .accessibilityLabel(group.rawValue).accessibilityValue(selected ? "Selected" : "Not selected")
            .accessibilityHint("Show tasks to " + group.rawValue.lowercased())
    }
}
