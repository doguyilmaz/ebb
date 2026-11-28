import SwiftUI

struct QuickActionTile: View {
    let title: String
    let symbol: String
    let hint: String
    let usesKeyboard: Bool
    let target: QuickActionFocus
    let focus: FocusState<QuickActionFocus?>.Binding
    var compact = false
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: compact ? 13 : 16, weight: .medium))
                    .foregroundStyle(compact ? EbbTheme.secondary : EbbTheme.tide)
                    .frame(width: 25, height: 25).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(compact ? EbbTheme.caption.weight(.medium) : EbbTheme.body.weight(.semibold)).lineLimit(1)
                    Text(hint).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(2)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(EbbTheme.muted).accessibilityHidden(true)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
        }.buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 8, focused: usesKeyboard && focus.wrappedValue == target))
            .focused(focus, equals: target).modifier(QuietFocusStyle())
            .frame(height: compact ? 42 : 50).help(hint)
            .accessibilityLabel(title).accessibilityHint(hint)
    }
}
