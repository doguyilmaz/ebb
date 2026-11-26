import SwiftUI

struct QuickActionTile: View {
    let action: WorkspaceQuickAction
    let usesKeyboard: Bool
    let choose: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 14) {
                Image(systemName: action.symbol).font(.system(size: 19)).foregroundStyle(EbbTheme.tide)
                    .frame(width: 40, height: 40)
                    .background(EbbTheme.tide.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 5) {
                    Text(action.title).font(.system(size: 15, weight: .medium)).lineLimit(1)
                    Text(action.searchHint).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(2)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(EbbTheme.muted).accessibilityHidden(true)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(12)
        }.buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 10, focused: usesKeyboard && focused))
            .focused($focused).modifier(QuietFocusStyle())
            .frame(height: 76).help(action.searchHint)
            .accessibilityLabel(action.title).accessibilityHint(action.searchHint)
    }
}
