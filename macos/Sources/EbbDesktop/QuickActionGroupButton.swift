import SwiftUI

struct QuickActionGroupButton: View {
    let group: QuickActionGroup
    let selected: Bool
    let choose: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 8) {
                Image(systemName: group.symbol).font(.system(size: 15))
                Text(group.rawValue).font(.system(size: 13, weight: .semibold))
            }.foregroundStyle(selected ? EbbTheme.tide : EbbTheme.secondary)
                .frame(maxWidth: .infinity).frame(height: 42)
        }.buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 9, selected: selected, selectedFillOpacity: 0.1, showsBorder: true, focused: focused))
            .focused($focused).modifier(QuietFocusStyle())
            .accessibilityLabel(group.rawValue).accessibilityValue(selected ? "Selected" : "Not selected")
            .accessibilityHint("Show tasks to " + group.rawValue.lowercased())
    }
}
