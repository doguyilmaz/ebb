import SwiftUI

struct QuickActionSearchButton: View {
    let choose: () -> Void
    @State private var hovered = false
    @FocusState private var focused: Bool

    var body: some View {
        Button(action: choose) {
            Label("Search…", systemImage: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(EbbTheme.ink)
                .padding(.horizontal, 10).frame(height: 28)
                .background(hovered || focused ? EbbTheme.pressed : EbbTheme.raised,
                            in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(focused ? EbbTheme.tide : .clear, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 7))
        }.buttonStyle(.plain).focused($focused).modifier(QuietFocusStyle())
            .onHover { hovered = $0 }
            .help("Search all tasks, files and pages · ⌘K")
    }
}
