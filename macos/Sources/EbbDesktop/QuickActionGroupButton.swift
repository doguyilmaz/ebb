import SwiftUI

struct QuickActionGroupButton: View {
    let group: QuickActionGroup
    let selected: Bool
    let usesKeyboard: Bool
    let focus: FocusState<QuickActionFocus?>.Binding
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 6) {
                Image(systemName: group.symbol).font(.system(size: 13, weight: .medium)).frame(width: 16)
                    .accessibilityHidden(true)
                Text(group.rawValue).font(EbbTheme.caption.weight(selected ? .semibold : .medium)).lineLimit(1)
            }.foregroundStyle(selected ? EbbTheme.tide : EbbTheme.secondary)
                .padding(.horizontal, 7).frame(maxWidth: .infinity, alignment: .leading).frame(height: 37)
        }.buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 7, selected: selected, selectedFillOpacity: 0.11,
                                           focused: usesKeyboard && focus.wrappedValue == .group(group)))
            .focused(focus, equals: .group(group)).modifier(QuietFocusStyle())
            .accessibilityLabel(group.rawValue).accessibilityValue(selected ? "Selected" : "Not selected")
            .accessibilityHint("Show tasks to " + group.rawValue.lowercased())
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("quick-actions.group." + group.symbol)
    }
}
