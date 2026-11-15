import SwiftUI

struct QuickActionTile: View {
    let action: WorkspaceQuickAction
    let tint: Color
    let choose: () -> Void
    @State private var hovered = false
    @FocusState private var focused: Bool

    var body: some View {
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 7) {
                Image(systemName: action.symbol).font(.system(size: 18)).foregroundStyle(tint)
                Text(action.title).font(.system(size: 14, weight: .medium)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Text(action.searchHint).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(12).contentShape(RoundedRectangle(cornerRadius: 10))
                .background(hovered || focused ? EbbTheme.raised : .clear, in: RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain).focused($focused).modifier(QuietFocusStyle()).onHover { hovered = $0 }
            .frame(height: 124).help(action.searchHint)
            .accessibilityLabel(action.title).accessibilityHint(action.searchHint)
    }
}
