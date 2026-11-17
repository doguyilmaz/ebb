import SwiftUI

struct QuickActionGroupButton: View {
    let group: QuickActionGroup
    let selected: Bool
    let choose: () -> Void
    @State private var hovered = false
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
                .background(selected ? tint.opacity(0.12) : hovered || focused ? EbbTheme.raised : .clear,
                            in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(selected ? tint.opacity(0.4) : focused ? EbbTheme.control : .clear, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain).focused($focused).modifier(QuietFocusStyle())
            .onHover { hovered = $0 }
            .accessibilityLabel(group.rawValue).accessibilityValue(selected ? "Selected" : "Not selected")
            .accessibilityHint("Show tasks to " + group.rawValue.lowercased())
    }
}
