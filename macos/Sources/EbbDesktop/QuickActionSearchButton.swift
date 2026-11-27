import SwiftUI

struct QuickActionSearchButton: View {
    let usesKeyboard: Bool
    let choose: () -> Void
    @State private var hovered = false
    @FocusState private var focused: Bool

    var body: some View {
        let showsFocus = usesKeyboard && focused
        Button(action: choose) {
            Label("Find a task…", systemImage: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(EbbTheme.ink)
                .padding(.horizontal, 10).frame(height: 28)
                .background(hovered || showsFocus ? EbbTheme.pressed : EbbTheme.raised,
                            in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(showsFocus ? EbbTheme.tide : .clear, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 7))
        }.buttonStyle(.plain).focused($focused).modifier(QuietFocusStyle())
            .accessibilityIdentifier("quick-actions.search")
            .onHover { hovered = $0 }
            .help("Search tasks in ebb, starting with this group")
    }
}
