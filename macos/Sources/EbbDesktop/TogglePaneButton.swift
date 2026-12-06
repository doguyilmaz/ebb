import SwiftUI

struct TogglePaneButton: View {
    let title: String
    let symbol: String
    let focused: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(EbbTheme.tide)
                .padding(.horizontal, 8)
                .frame(minHeight: 30)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .modifier(QuietFocusStyle())
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(EbbTheme.tide.opacity(focused ? 1 : 0), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}
